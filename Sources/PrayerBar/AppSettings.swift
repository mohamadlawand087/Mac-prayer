import Foundation
import Combine

/// User preferences, persisted in UserDefaults.
final class AppSettings: ObservableObject {
    /// Where preferences live. The debug print mode swaps this so it never touches real settings.
    static var store = UserDefaults.standard
    static let shared = AppSettings()
    private let d = AppSettings.store

    // Menu bar display
    @Published var showCountdown: Bool { didSet { d.set(showCountdown, forKey: "showCountdown") } }
    @Published var compact: Bool { didSet { d.set(compact, forKey: "compact") } }
    /// Pulse the pill in the last `pulseMinutes` before a prayer.
    @Published var pulse: Bool { didSet { d.set(pulse, forKey: "pulse") } }
    @Published var pulseMinutes: Int { didSet { d.set(pulseMinutes, forKey: "pulseMinutes") } }
    /// How long the "it's time" state stays up after the adhan. 0 = off.
    @Published var nowMinutes: Int { didSet { d.set(nowMinutes, forKey: "nowMinutes") } }

    // Colour thresholds, in minutes before the next prayer
    @Published var greenMinutes: Int { didSet { d.set(greenMinutes, forKey: "greenMinutes") } }
    @Published var amberMinutes: Int { didSet { d.set(amberMinutes, forKey: "amberMinutes") } }
    @Published var redMinutes: Int { didSet { d.set(redMinutes, forKey: "redMinutes") } }

    // Notifications and sound
    @Published var notifyAtTime: Bool { didSet { d.set(notifyAtTime, forKey: "notifyAtTime") } }
    /// 0 = no reminder before the prayer.
    @Published var preReminderMinutes: Int { didSet { d.set(preReminderMinutes, forKey: "preReminderMinutes") } }
    @Published var adhanAudio: Bool { didSet { d.set(adhanAudio, forKey: "adhanAudio") } }
    @Published var adhanFile: String { didSet { d.set(adhanFile, forKey: "adhanFile") } }
    /// Empty = use `adhanFile` for Fajr too.
    @Published var fajrAdhanFile: String { didSet { d.set(fajrAdhanFile, forKey: "fajrAdhanFile") } }

    // Friday
    @Published var jumuah: Bool { didSet { d.set(jumuah, forKey: "jumuah") } }
    /// 0 = no extra Friday reminder.
    @Published var jumuahReminderMinutes: Int { didSet { d.set(jumuahReminderMinutes, forKey: "jumuahReminderMinutes") } }

    // Language and format
    @Published var arabicNames: Bool { didSet { d.set(arabicNames, forKey: "arabicNames") } }
    /// "system", "12" or "24".
    @Published var timeFormat: String { didSet { d.set(timeFormat, forKey: "timeFormat") } }

    // Dropdown extras
    @Published var showExtras: Bool { didSet { d.set(showExtras, forKey: "showExtras") } }
    @Published var prayerLog: Bool { didSet { d.set(prayerLog, forKey: "prayerLog") } }
    /// "auto" (only in Ramadan), "always" or "off".
    @Published var ramadanMode: String { didSet { d.set(ramadanMode, forKey: "ramadanMode") } }

    // Focus, via Shortcuts
    @Published var focusShortcutOn: String { didSet { d.set(focusShortcutOn, forKey: "focusShortcutOn") } }
    @Published var focusShortcutOff: String { didSet { d.set(focusShortcutOff, forKey: "focusShortcutOff") } }
    @Published var focusMinutes: Int { didSet { d.set(focusMinutes, forKey: "focusMinutes") } }

    // Calendar, hotkey, travel
    @Published var calendarSync: Bool { didSet { d.set(calendarSync, forKey: "calendarSync") } }
    @Published var hotkey: Bool { didSet { d.set(hotkey, forKey: "hotkey") } }
    @Published var travelNotify: Bool { didSet { d.set(travelNotify, forKey: "travelNotify") } }

    // Calculation
    @Published var method: String { didSet { d.set(method, forKey: "method") } }
    @Published var hanafiAsr: Bool { didSet { d.set(hanafiAsr, forKey: "hanafiAsr") } }
    /// Minute offsets, indexed by PrayerKind.rawValue.
    @Published var adjustments: [Int] { didSet { d.set(adjustments, forKey: "adjustments") } }

    // Location
    @Published var useAutoLocation: Bool { didSet { d.set(useAutoLocation, forKey: "useAutoLocation") } }
    @Published var autoPlace: Place? { didSet { save(autoPlace, "autoPlace") } }
    @Published var manualPlace: Place? { didSet { save(manualPlace, "manualPlace") } }

    private init() {
        d.register(defaults: [
            "showCountdown": true,
            "compact": false,
            "pulse": true,
            "pulseMinutes": 5,
            "nowMinutes": 10,
            "greenMinutes": 60,
            "amberMinutes": 30,
            "redMinutes": 10,
            "notifyAtTime": true,
            "preReminderMinutes": 15,
            "adhanAudio": false,
            "jumuah": true,
            "jumuahReminderMinutes": 0,
            "arabicNames": false,
            "timeFormat": "system",
            "showExtras": true,
            "prayerLog": true,
            "ramadanMode": "auto",
            "focusMinutes": 15,
            "calendarSync": false,
            "hotkey": true,
            "travelNotify": true,
            "method": "muslimWorldLeague",
            "hanafiAsr": false,
            "useAutoLocation": true,
        ])
        showCountdown = d.bool(forKey: "showCountdown")
        compact = d.bool(forKey: "compact")
        pulse = d.bool(forKey: "pulse")
        pulseMinutes = d.integer(forKey: "pulseMinutes")
        nowMinutes = d.integer(forKey: "nowMinutes")
        greenMinutes = d.integer(forKey: "greenMinutes")
        amberMinutes = d.integer(forKey: "amberMinutes")
        redMinutes = d.integer(forKey: "redMinutes")
        notifyAtTime = d.bool(forKey: "notifyAtTime")
        preReminderMinutes = d.integer(forKey: "preReminderMinutes")
        adhanAudio = d.bool(forKey: "adhanAudio")
        adhanFile = d.string(forKey: "adhanFile") ?? ""
        fajrAdhanFile = d.string(forKey: "fajrAdhanFile") ?? ""
        jumuah = d.bool(forKey: "jumuah")
        jumuahReminderMinutes = d.integer(forKey: "jumuahReminderMinutes")
        arabicNames = d.bool(forKey: "arabicNames")
        timeFormat = d.string(forKey: "timeFormat") ?? "system"
        showExtras = d.bool(forKey: "showExtras")
        prayerLog = d.bool(forKey: "prayerLog")
        ramadanMode = d.string(forKey: "ramadanMode") ?? "auto"
        focusShortcutOn = d.string(forKey: "focusShortcutOn") ?? ""
        focusShortcutOff = d.string(forKey: "focusShortcutOff") ?? ""
        focusMinutes = d.integer(forKey: "focusMinutes")
        calendarSync = d.bool(forKey: "calendarSync")
        hotkey = d.bool(forKey: "hotkey")
        travelNotify = d.bool(forKey: "travelNotify")
        method = d.string(forKey: "method") ?? "muslimWorldLeague"
        hanafiAsr = d.bool(forKey: "hanafiAsr")
        let adj = d.array(forKey: "adjustments") as? [Int] ?? []
        adjustments = adj.count == PrayerKind.allCases.count ? adj : Array(repeating: 0, count: PrayerKind.allCases.count)
        useAutoLocation = d.bool(forKey: "useAutoLocation")
        autoPlace = Self.load("autoPlace")
        manualPlace = Self.load("manualPlace")
    }

    /// The place prayer times are currently calculated for.
    var activePlace: Place? { useAutoLocation ? autoPlace : manualPlace }

    private func save(_ place: Place?, _ key: String) {
        if let place, let data = try? JSONEncoder().encode(place) {
            d.set(data, forKey: key)
        } else {
            d.removeObject(forKey: key)
        }
    }

    private static func load(_ key: String) -> Place? {
        guard let data = store.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Place.self, from: data)
    }
}

struct Place: Codable, Equatable {
    var name: String
    var latitude: Double
    var longitude: Double
    /// nil means "use the Mac's current time zone".
    var timeZoneID: String?

    var timeZone: TimeZone { timeZoneID.flatMap(TimeZone.init(identifier:)) ?? .current }
}

/// Which prayers were ticked off on which day, and the streak that follows from it.
final class PrayerLog: ObservableObject {
    static let shared = PrayerLog()
    private static let all: Set<Int> = Set(PrayerKind.allCases.filter(\.isPrayer).map(\.rawValue))

    /// "yyyy-MM-dd" → raw values of the prayers ticked that day.
    @Published var days: [String: [Int]] {
        didSet { UserDefaults.standard.set(days, forKey: "prayerLogDays") }
    }

    private init() {
        days = UserDefaults.standard.dictionary(forKey: "prayerLogDays") as? [String: [Int]] ?? [:]
    }

    func isDone(_ kind: PrayerKind, day: String) -> Bool {
        days[day]?.contains(kind.rawValue) ?? false
    }

    func toggle(_ kind: PrayerKind, day: String) {
        var list = days[day] ?? []
        if let i = list.firstIndex(of: kind.rawValue) { list.remove(at: i) } else { list.append(kind.rawValue) }
        days[day] = list.isEmpty ? nil : list
    }

    private func isComplete(_ day: String) -> Bool {
        Set(days[day] ?? []).isSuperset(of: Self.all)
    }

    /// Consecutive days with all five prayers ticked. Today counts once it is complete,
    /// and an incomplete today does not break a streak that ran up to yesterday.
    func streak(today: Date, timeZone: TimeZone) -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        var day = today
        if !isComplete(Format.dayKey(day, in: timeZone)) {
            guard let previous = cal.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = previous
        }
        var count = 0
        while isComplete(Format.dayKey(day, in: timeZone)) {
            count += 1
            guard let previous = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }
}
