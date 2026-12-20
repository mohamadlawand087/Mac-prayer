import AppKit
import AVFoundation
import Carbon.HIToolbox
import EventKit
import UserNotifications

// MARK: - Notifications

final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private var center: UNUserNotificationCenter { .current() }
    private static let category = "PRAYER", markAction = "MARK_PRAYED", snoozeAction = "SNOOZE"
    static let snoozeSeconds: TimeInterval = 600

    func start() {
        center.delegate = self
        registerActions()
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Buttons on prayer alerts. Called again when the language changes.
    func registerActions() {
        let mark = UNNotificationAction(identifier: Self.markAction, title: L.t("Mark as prayed"), options: [])
        let snooze = UNNotificationAction(identifier: Self.snoozeAction, title: L.t("Remind me in 10 minutes"), options: [])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.category, actions: [mark, snooze], intentIdentifiers: [], options: [])
        ])
    }

    /// Pass `prayer` to attach the "Mark as prayed" and "Remind me" buttons.
    func post(title: String, body: String, sound: Bool, prayer: (kind: PrayerKind, dayKey: String)? = nil) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if sound { content.sound = .default }
        if let prayer {
            content.categoryIdentifier = Self.category
            content.userInfo = ["kind": prayer.kind.rawValue, "day": prayer.dayKey]
        }
        center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    // Show banners even though the app counts as "in the foreground".
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let old = response.notification.request.content
        switch response.actionIdentifier {
        case Self.markAction:
            if let raw = old.userInfo["kind"] as? Int, let kind = PrayerKind(rawValue: raw),
               let day = old.userInfo["day"] as? String {
                DispatchQueue.main.async { PrayerLog.shared.mark(kind, day: day) }
            }
        case Self.snoozeAction:
            let again = UNMutableNotificationContent()
            again.title = old.title
            again.body = old.body
            again.sound = .default
            again.categoryIdentifier = old.categoryIdentifier
            again.userInfo = old.userInfo
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: Self.snoozeSeconds, repeats: false)
            center.add(UNNotificationRequest(identifier: UUID().uuidString, content: again, trigger: trigger))
        default:
            break
        }
        completionHandler()
    }
}

// MARK: - Adhan audio

final class AdhanPlayer {
    private var player: AVAudioPlayer?

    /// Plays the chosen adhan file. Returns false if none is set or it can't be played.
    @discardableResult
    func play(fajr: Bool, settings: AppSettings) -> Bool {
        let path = (fajr && !settings.fajrAdhanFile.isEmpty) ? settings.fajrAdhanFile : settings.adhanFile
        guard !path.isEmpty, let p = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path)) else { return false }
        player = p
        return p.play()
    }

    func stop() {
        player?.stop()
        player = nil
    }
}

// MARK: - Global hotkey (Control-Option-P)

final class HotKey {
    static var action: (() -> Void)?
    private var ref: EventHotKeyRef?
    private var handlerInstalled = false

    func setEnabled(_ enabled: Bool) {
        if enabled, ref == nil {
            if !handlerInstalled {
                var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
                InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                    HotKey.action?()
                    return noErr
                }, 1, &spec, nil, nil)
                handlerInstalled = true
            }
            let id = EventHotKeyID(signature: OSType(0x5052_4252), id: 1) // "PRBR"
            RegisterEventHotKey(UInt32(kVK_ANSI_P), UInt32(controlKey | optionKey), id,
                                GetApplicationEventTarget(), 0, &ref)
        } else if !enabled, let existing = ref {
            UnregisterEventHotKey(existing)
            ref = nil
        }
    }
}

// MARK: - Focus, via the Shortcuts app

enum Shortcuts {
    /// Runs a shortcut by name. macOS has no public API to switch Focus directly,
    /// so the user points us at shortcuts that do it.
    static func run(_ name: String) {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["run", name]
        try? process.run()
    }
}

// MARK: - Calendar

/// Keeps the next 7 days of prayer times in a dedicated "Prayer Times" calendar.
final class CalendarSync {
    private let store = EKEventStore()
    private var lastSignature = ""
    private let calendarIDKey = "prayerCalendarID"
    static let days = 7

    func reset() { lastSignature = "" }

    /// Re-writes the events when the day or anything affecting the times has changed.
    func syncIfNeeded(settings: AppSettings, snapshot: Snapshot, report: @escaping (String) -> Void) {
        guard settings.calendarSync else { return }
        let signature = [snapshot.dayKey, "\(snapshot.place)", settings.method, "\(settings.hanafiAsr)",
                         "\(settings.adjustments)", "\(settings.arabic)", "\(settings.jumuah)"].joined(separator: "|")
        guard signature != lastSignature else { return }
        lastSignature = signature

        let done: (Bool, Error?) -> Void = { [weak self] granted, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                guard granted else {
                    report(L.t("Calendar access is off. Allow it in System Settings → Privacy & Security → Calendars."))
                    return
                }
                do {
                    let count = try self.write(settings: settings, place: snapshot.place)
                    report(L.t("%@ events in the \"Prayer Times\" calendar, next %@ days.", L.n(count), L.n(Self.days)))
                } catch {
                    report(L.t("Couldn't update the calendar: %@", error.localizedDescription))
                }
            }
        }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents(completion: done)
        } else {
            store.requestAccess(to: .event, completion: done)
        }
    }

    private func calendar() throws -> EKCalendar {
        if let id = UserDefaults.standard.string(forKey: calendarIDKey), let existing = store.calendar(withIdentifier: id) {
            return existing
        }
        let cal = EKCalendar(for: .event, eventStore: store)
        cal.title = "Prayer Times"
        guard let source = store.defaultCalendarForNewEvents?.source
                ?? store.sources.first(where: { $0.sourceType == .local })
                ?? store.sources.first else {
            throw NSError(domain: "PrayerBar", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "No calendar account to create the calendar in."])
        }
        cal.source = source
        try store.saveCalendar(cal, commit: true)
        UserDefaults.standard.set(cal.calendarIdentifier, forKey: calendarIDKey)
        return cal
    }

    private func write(settings: AppSettings, place: Place) throws -> Int {
        let target = try calendar()
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = place.timeZone
        let start = cal.startOfDay(for: Date())
        guard let end = cal.date(byAdding: .day, value: Self.days, to: start) else { return 0 }

        // Only ever touches events inside our own calendar.
        let existing = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: [target]))
        for event in existing { try store.remove(event, span: .thisEvent, commit: false) }

        var count = 0
        for offset in 0..<Self.days {
            guard let day = cal.date(byAdding: .day, value: offset, to: start.addingTimeInterval(12 * 3600)),
                  let times = PrayerEngine.day(on: day, place: place, settings: settings) else { continue }
            for entry in times.entries where entry.kind.isPrayer {
                let event = EKEvent(eventStore: store)
                event.title = Names.name(entry, settings)
                event.startDate = entry.date
                event.endDate = entry.date.addingTimeInterval(15 * 60)
                event.timeZone = place.timeZone
                event.calendar = target
                try store.save(event, span: .thisEvent, commit: false)
                count += 1
            }
        }
        try store.commit()
        return count
    }
}
