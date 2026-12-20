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

        let root = RootView(model: model, settings: settings, location: location, log: PrayerLog.shared)
        let host = NSHostingController(rootView: root)
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient

        notifier.start()
        HotKey.action = { [weak self] in self?.togglePopover() }
        model.sendTest = { [weak self] in self?.sendTest() }
        location.onCityChange = { [weak self] city in
            guard let self, self.settings.travelNotify else { return }
            self.notifier.post(title: "Now in \(city)", body: "Prayer times updated for your new location.", sound: false)
        }

        // Any settings change takes effect on the next run-loop turn.
        settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.settingsChanged() }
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
            render(text: "Set location", color: nil, dim: false)
            return
        }

        fireEvents(snap, now: now)

        let arabic = settings.arabicNames
        if let current = snap.current {
            // "It's time" state, held for a few minutes after the adhan.
            render(text: "\(Names.name(current, settings)) \(arabic ? "الآن" : "now")", color: Urgency.red, dim: false)
            return
        }

        let name = Names.name(snap.next, settings)
        let value = settings.showCountdown
            ? Format.countdown(minutes: snap.minutesLeft)
            : Format.time(snap.next.date, in: snap.place.timeZone)
        let text: String
        if settings.compact {
            text = value
        } else if settings.showCountdown && !arabic {
            text = "\(name) in \(value)"
        } else {
            text = "\(name) \(value)"
        }

        let exactMinutes = snap.next.date.timeIntervalSince(now) / 60
        let pulsing = settings.pulse && exactMinutes <= Double(settings.pulseMinutes)
        let dim = pulsing && Int(now.timeIntervalSinceReferenceDate) % 2 == 0
        render(text: text, color: Urgency.color(minutesLeft: exactMinutes, settings: settings), dim: dim)
    }

    /// Fires notifications, adhan audio and Focus shortcuts as their moments pass.
    private func fireEvents(_ snap: Snapshot, now: Date) {
        // True once, on the tick where `t` goes by. Long gaps (sleep) are skipped, not replayed.
        func crossed(_ t: Date) -> Bool {
            lastTick < t && t <= now && now.timeIntervalSince(t) < 90
        }

        for entry in snap.today where entry.kind.isPrayer {
            let name = Names.name(entry, settings)
            let time = Format.time(entry.date, in: snap.place.timeZone)

            if crossed(entry.date) {
                let playing = settings.adhanAudio && adhan.play(fajr: entry.kind == .fajr, settings: settings)
                if settings.notifyAtTime {
                    notifier.post(title: name, body: "It's time for \(name) · \(time)", sound: !playing)
                }
                Shortcuts.run(settings.focusShortcutOn)
            }

            let pre = settings.preReminderMinutes
            if pre > 0, crossed(entry.date.addingTimeInterval(TimeInterval(-pre * 60))) {
                notifier.post(title: "\(name) in \(pre) minutes", body: "At \(time)", sound: true)
            }

            let friday = settings.jumuahReminderMinutes
            if entry.isJumuah, settings.jumuah, friday > 0, friday != pre,
               crossed(entry.date.addingTimeInterval(TimeInterval(-friday * 60))) {
                notifier.post(title: "\(name) in \(friday) minutes", body: "At \(time)", sound: true)
            }

            if crossed(entry.date.addingTimeInterval(TimeInterval(settings.focusMinutes * 60))) {
                Shortcuts.run(settings.focusShortcutOff)
            }
        }
    }

    private func sendTest() {
        let playing = settings.adhanAudio && adhan.play(fajr: false, settings: settings)
        notifier.post(title: "PrayerBar test", body: "This is how a prayer-time alert looks.", sound: !playing)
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

/// Maps "minutes until the next prayer" to a colour.
enum Urgency {
    static let green = NSColor(srgbRed: 0.18, green: 0.62, blue: 0.32, alpha: 1)
    static let amber = NSColor(srgbRed: 0.96, green: 0.66, blue: 0.12, alpha: 1)
    static let red = NSColor(srgbRed: 0.85, green: 0.18, blue: 0.17, alpha: 1)

    /// nil = far away, draw the plain menu bar text.
    /// Otherwise green at the first threshold, blending to amber at the second and red at the third.
    static func color(minutesLeft m: Double, settings: AppSettings) -> NSColor? {
        let g = Double(settings.greenMinutes), a = Double(settings.amberMinutes), r = Double(settings.redMinutes)
        if m > g { return nil }
        if m > a { return blend(green, amber, g > a ? (g - m) / (g - a) : 1) }
        if m > r { return blend(amber, red, a > r ? (a - m) / (a - r) : 1) }
        return red
    }

    static func blend(_ x: NSColor, _ y: NSColor, _ t: Double) -> NSColor {
        let t = CGFloat(min(max(t, 0), 1))
        // Quantise so the menu bar image is not redrawn for invisible changes.
        let q = (t * 40).rounded() / 40
        return NSColor(srgbRed: x.redComponent + (y.redComponent - x.redComponent) * q,
                       green: x.greenComponent + (y.greenComponent - x.greenComponent) * q,
                       blue: x.blueComponent + (y.blueComponent - x.blueComponent) * q,
                       alpha: 1)
    }

    /// `dim` is the "off" half of the pulse: the fill fades, the text stays readable.
    static func pill(text: String, color: NSColor, dim: Bool) -> NSImage {
        let luminance = 0.299 * color.redComponent + 0.587 * color.greenComponent + 0.114 * color.blueComponent
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold),
            .foregroundColor: luminance > 0.6 ? NSColor.black : NSColor.white,
        ]
        let string = NSAttributedString(string: text, attributes: attrs)
        let textSize = string.size()
        let size = NSSize(width: ceil(textSize.width) + 16, height: 18)

        let image = NSImage(size: size, flipped: false) { rect in
            let fill = dim ? (color.blended(withFraction: 0.35, of: .black) ?? color) : color
            fill.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5).fill()
            string.draw(at: NSPoint(x: (rect.width - textSize.width) / 2,
                                    y: (rect.height - textSize.height) / 2))
            return true
        }
        image.isTemplate = false
        return image
    }
}
