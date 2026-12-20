import AppKit
import SwiftUI
import Combine
import ServiceManagement

final class ViewModel: ObservableObject {
    @Published var snapshot: Snapshot?
    @Published var showingSettings = false

    // Settings screen state
    @Published var cityQuery = ""
    @Published var searching = false
    @Published var cityError: String?
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published var loginError: String?
    @Published var calendarStatus: String?

    /// Fires a sample notification and adhan, wired up by the app delegate.
    var sendTest: (() -> Void)?
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings.shared
    private let log = PrayerLog.shared
    private let model = ViewModel()
    private lazy var location = LocationService(settings: settings)
    private let notifier = Notifier()
    private let adhan = AdhanPlayer()
    private let hotKey = HotKey()
    private let calendarSync = CalendarSync()

    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var lastRender: (text: String, color: NSColor?, dim: Bool)?
    private var lastLocationRefresh = Date.distantPast
    private var lastTick = Date()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover)

        let root = RootView(model: model, settings: settings, location: location, log: log)
        let host = NSHostingController(rootView: root)
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient

        notifier.start()
        HotKey.action = { [weak self] in self?.togglePopover() }
        model.sendTest = { [weak self] in self?.sendTest() }
        location.onCityChange = { [weak self] city in
            guard let self, self.settings.travelNotify else { return }
            self.notifier.post(title: L.t("Now in %@", city),
                               body: L.t("Prayer times updated for your new location."), sound: false)
        }

        // Any settings change takes effect on the next run-loop turn.
        settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.settingsChanged() }
            .store(in: &cancellables)
        // Ticking a prayer can change what the menu bar shows.
        log.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.tick() }
            .store(in: &cancellables)

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(environmentChanged), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(environmentChanged), name: .NSSystemTimeZoneDidChange, object: nil)

        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t

        hotKey.setEnabled(settings.hotkey)
        location.refresh()
        tick()
    }

    private func settingsChanged() {
        hotKey.setEnabled(settings.hotkey)
        notifier.registerActions()
        if !settings.calendarSync {
            calendarSync.reset()
            if model.calendarStatus != nil { model.calendarStatus = nil }
        }
        location.refresh()
        lastRender = nil
        tick()
        syncCalendar()
    }

    /// Woke from sleep or the time zone changed: likely travel, so re-check everything now.
    @objc private func environmentChanged() {
        NSTimeZone.resetSystemTimeZone()
        lastLocationRefresh = .distantPast
        lastRender = nil
        tick()
    }

    private func syncCalendar() {
        guard let snap = model.snapshot else { return }
        calendarSync.syncIfNeeded(settings: settings, snapshot: snap) { [weak self] status in
            self?.model.calendarStatus = status
        }
    }

    // MARK: - Once a second

    private func tick() {
        let now = Date()
        defer { lastTick = now }

        // Re-check location every 30 minutes so travel is picked up.
        if now.timeIntervalSince(lastLocationRefresh) > 1800 {
            lastLocationRefresh = now
            location.refresh()
        }

        let snap = PrayerEngine.snapshot(now: now, settings: settings)
        if snap != model.snapshot {
            let dayChanged = snap?.dayKey != model.snapshot?.dayKey || snap?.place != model.snapshot?.place
            model.snapshot = snap
            if dayChanged { syncCalendar() }
        }

        guard let snap else {
            render(text: L.t("Set location"), color: nil, dim: false)
            return
        }

        fireEvents(snap, now: now)

        let display = MenuBar.display(snap, now: now, settings: settings, log: log)
        if display.alwaysRed {
            render(text: display.text, color: Urgency.red, dim: false)
        } else {
            let pulsing = settings.pulse && display.colourMinutes <= Double(settings.pulseMinutes)
            let dim = pulsing && Int(now.timeIntervalSinceReferenceDate) % 2 == 0
            render(text: display.text, color: Urgency.color(minutesLeft: display.colourMinutes, settings: settings), dim: dim)
        }
    }

    /// Fires notifications, adhan audio and Focus shortcuts as their moments pass.
    private func fireEvents(_ snap: Snapshot, now: Date) {
        let tz = snap.place.timeZone

        // A gap of more than 90 seconds between ticks means the Mac was asleep.
        if now.timeIntervalSince(lastTick) > 90, settings.notifyAtTime, settings.notifyMissed {
            let missed = Events.missed(snap.today, after: lastTick, now: now)
            if let latest = missed.last {
                let names = missed.map { Names.name($0, settings) }.joined(separator: L.arabic ? "، " : ", ")
                notifier.post(title: L.t("You missed the %@ alert", names),
                              body: L.t("%@ came in at %@, while your Mac was asleep.",
                                        Names.name(latest, settings), Format.time(latest.date, in: tz)),
                              sound: true, prayer: (latest.kind, snap.dayKey))
            }
        }

        // True once, on the tick where `t` goes by. Long gaps (sleep) are skipped, not replayed.
        func crossed(_ t: Date) -> Bool {
            lastTick < t && t <= now && now.timeIntervalSince(t) < 90
        }

        for entry in snap.today where entry.kind.isPrayer {
            let name = Names.name(entry, settings)
            let time = Format.time(entry.date, in: tz)

            if crossed(entry.date) {
                let playing = settings.adhanAudio && adhan.play(fajr: entry.kind == .fajr, settings: settings)
                if settings.notifyAtTime {
                    notifier.post(title: name, body: L.t("It's time for %@ · %@", name, time),
                                  sound: !playing, prayer: (entry.kind, snap.dayKey))
                }
                Shortcuts.run(settings.focusShortcutOn)
            }

            let pre = settings.preReminderMinutes
            if pre > 0, crossed(entry.date.addingTimeInterval(TimeInterval(-pre * 60))) {
                notifier.post(title: L.t("%@ in %@ minutes", name, L.n(pre)), body: L.t("At %@", time), sound: true)
            }

            let friday = settings.jumuahReminderMinutes
            if entry.isJumuah, settings.jumuah, friday > 0, friday != pre,
               crossed(entry.date.addingTimeInterval(TimeInterval(-friday * 60))) {
                notifier.post(title: L.t("%@ in %@ minutes", name, L.n(friday)), body: L.t("At %@", time), sound: true)
            }

            if let iqamah = entry.iqamah, settings.notifyIqamah, crossed(iqamah) {
                notifier.post(title: L.t("Iqamah for %@", name), body: L.t("At %@", Format.time(iqamah, in: tz)),
                              sound: true, prayer: (entry.kind, snap.dayKey))
            }

            if crossed(entry.date.addingTimeInterval(TimeInterval(settings.focusMinutes * 60))) {
                Shortcuts.run(settings.focusShortcutOff)
            }
        }

        // Fasting reminder, the evening before: 20 minutes after Maghrib.
        if let reason = snap.fastingTomorrow,
           crossed(snap.today[PrayerKind.maghrib.rawValue].date.addingTimeInterval(20 * 60)) {
            notifier.post(title: L.t("Fasting tomorrow"), body: L.t(reason), sound: true)
        }
    }

    private func sendTest() {
        let playing = settings.adhanAudio && adhan.play(fajr: false, settings: settings)
        let prayer = model.snapshot.map { (($0.window?.entry.kind ?? .dhuhr), $0.window?.dayKey ?? $0.dayKey) }
        notifier.post(title: L.t("PrayerBar test"), body: L.t("This is how a prayer-time alert looks."),
                      sound: !playing, prayer: prayer)
    }

    // MARK: - Menu bar item

    private func render(text: String, color: NSColor?, dim: Bool) {
        if let last = lastRender, last.text == text, last.color == color, last.dim == dim { return }
        lastRender = (text, color, dim)
        guard let button = statusItem.button else { return }

        if let color {
            button.attributedTitle = NSAttributedString(string: "")
            button.image = Urgency.pill(text: text, color: color, dim: dim)
            button.imagePosition = .imageOnly
        } else {
            button.image = nil
            button.imagePosition = .noImage
            button.attributedTitle = NSAttributedString(
                string: text,
                attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)])
        }
        button.setAccessibilityLabel(text)
    }

    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        adhan.stop()
        if popover.isShown {
            popover.performClose(nil)
        } else {
            model.showingSettings = false
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}
