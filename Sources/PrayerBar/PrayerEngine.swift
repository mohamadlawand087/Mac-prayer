import Foundation
import Adhan

enum PrayerKind: Int, CaseIterable {
    case fajr, sunrise, dhuhr, asr, maghrib, isha

    func name(arabic: Bool) -> String {
        switch self {
        case .fajr: return arabic ? "الفجر" : "Fajr"
        case .sunrise: return arabic ? "الشروق" : "Sunrise"
        case .dhuhr: return arabic ? "الظهر" : "Dhuhr"
        case .asr: return arabic ? "العصر" : "Asr"
        case .maghrib: return arabic ? "المغرب" : "Maghrib"
        case .isha: return arabic ? "العشاء" : "Isha"
        }
    }

    /// Sunrise is listed but never shown as the "next prayer".
    var isPrayer: Bool { self != .sunrise }
}

struct PrayerEntry: Equatable, Identifiable {
    let kind: PrayerKind
    let date: Date
    /// True for Dhuhr on a Friday.
    var isJumuah = false
    /// When the congregation starts, if iqamah times are set up.
    var iqamah: Date?
    var id: Int { kind.rawValue }
}

struct Extras: Equatable {
    let ishraq: Date
    let midnight: Date?
    let lastThird: Date?
    /// Degrees clockwise from true north.
    let qibla: Double
}

struct RamadanInfo: Equatable {
    /// true = counting down to iftar (Maghrib), false = to the end of suhoor (Fajr).
    let isIftar: Bool
    let date: Date
    let minutesLeft: Int
}

/// The prayer whose time is in now, and when that time runs out.
struct PrayerWindow: Equatable {
    let entry: PrayerEntry
    let end: Date
    let minutesLeft: Int
    /// The log day this prayer belongs to (yesterday's, for Isha after midnight).
    let dayKey: String
}

/// Everything the UI needs for one moment in time.
struct Snapshot: Equatable {
    let place: Place
    let today: [PrayerEntry]
    let next: PrayerEntry
    /// The prayer whose time has just come in, while the "it's time" state lasts.
    let current: PrayerEntry?
    /// The prayer whose adhan has passed but whose iqamah is still ahead.
    let iqamahPending: PrayerEntry?
    let iqamahMinutesLeft: Int
    let window: PrayerWindow?
    /// Whole minutes until `next`, rounded up.
    let minutesLeft: Int
    /// Start of the day `today` describes, used to notice date rollover.
    let dayStart: Date
    let dayKey: String
    let extras: Extras
    let ramadan: RamadanInfo?
    /// Reason today / tomorrow is a recommended fast, as an English key for `L.t`.
    let fastingToday: String?
    let fastingTomorrow: String?
}

let calculationMethods: [(id: String, label: String, method: CalculationMethod)] = [
    ("muslimWorldLeague", "Muslim World League", .muslimWorldLeague),
    ("moonsightingCommittee", "Moonsighting Committee", .moonsightingCommittee),
    ("ummAlQura", "Umm al-Qura (Makkah)", .ummAlQura),
    ("egyptian", "Egyptian General Authority", .egyptian),
    ("karachi", "Karachi (Univ. of Islamic Sciences)", .karachi),
    ("northAmerica", "ISNA (North America)", .northAmerica),
    ("dubai", "Dubai", .dubai),
    ("kuwait", "Kuwait", .kuwait),
    ("qatar", "Qatar", .qatar),
    ("singapore", "Singapore", .singapore),
    ("tehran", "Tehran", .tehran),
    ("turkey", "Turkey (Diyanet)", .turkey),
]

struct DayTimes {
    let entries: [PrayerEntry]
    let raw: PrayerTimes
    let dayKey: String

    func entry(_ kind: PrayerKind) -> PrayerEntry { entries[kind.rawValue] }
}

enum PrayerEngine {
    /// Seconds after sunrise at which Ishraq is shown.
    static let ishraqOffset: TimeInterval = 15 * 60

    static func day(on day: Date, place: Place, settings: AppSettings) -> DayTimes? {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = place.timeZone
        let comps = cal.dateComponents([.year, .month, .day], from: day)
        let isFriday = cal.component(.weekday, from: day) == 6

        let method = calculationMethods.first { $0.id == settings.method }?.method ?? .muslimWorldLeague
        var params = method.params
        params.madhab = settings.hanafiAsr ? .hanafi : .shafi
        let a = settings.adjustments
        params.adjustments = PrayerAdjustments(fajr: a[0], sunrise: a[1], dhuhr: a[2], asr: a[3], maghrib: a[4], isha: a[5])

        let coords = Coordinates(latitude: place.latitude, longitude: place.longitude)
        guard let t = PrayerTimes(coordinates: coords, date: comps, calculationParameters: params) else { return nil }

        func entry(_ kind: PrayerKind, _ date: Date) -> PrayerEntry {
            PrayerEntry(kind: kind, date: date, isJumuah: kind == .dhuhr && isFriday,
                        iqamah: iqamah(kind, adhan: date, day: comps, calendar: cal, settings: settings))
        }
        return DayTimes(entries: [
            entry(.fajr, t.fajr), entry(.sunrise, t.sunrise), entry(.dhuhr, t.dhuhr),
            entry(.asr, t.asr), entry(.maghrib, t.maghrib), entry(.isha, t.isha),
        ], raw: t, dayKey: Format.dayKey(day, in: place.timeZone))
    }

    /// A fixed "HH:mm" wins if it is sane (at or up to 3 hours after the adhan); otherwise the offset.
    static func iqamah(_ kind: PrayerKind, adhan: Date, day: DateComponents, calendar: Calendar, settings: AppSettings) -> Date? {
        guard settings.iqamahEnabled, kind.isPrayer else { return nil }
        let parts = settings.iqamahFixed[kind.rawValue].trimmingCharacters(in: .whitespaces).split(separator: ":")
        if parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]), (0..<24).contains(h), (0..<60).contains(m) {
            var c = day
            c.hour = h
            c.minute = m
            if let fixed = calendar.date(from: c), fixed >= adhan, fixed.timeIntervalSince(adhan) <= 3 * 3600 {
                return fixed
            }
        }
        let offset = settings.iqamahOffsets[kind.rawValue]
        return offset > 0 ? adhan.addingTimeInterval(TimeInterval(offset * 60)) : nil
    }

    static func snapshot(now: Date, settings: AppSettings) -> Snapshot? {
        guard let place = settings.activePlace,
              let today = day(on: now, place: place, settings: settings) else { return nil }

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = place.timeZone
        let tomorrowDate = cal.date(byAdding: .day, value: 1, to: now)
        let tomorrow = tomorrowDate.flatMap { day(on: $0, place: place, settings: settings) }
        let yesterday = cal.date(byAdding: .day, value: -1, to: now).flatMap { day(on: $0, place: place, settings: settings) }

        let tomorrowFajr = tomorrow?.entry(.fajr)
        guard let next = today.entries.first(where: { $0.kind.isPrayer && $0.date > now }) ?? tomorrowFajr else { return nil }

        let nowWindow = TimeInterval(settings.nowMinutes * 60)
        let current = today.entries.last { $0.kind.isPrayer && $0.date <= now && now.timeIntervalSince($0.date) < nowWindow }
        let pending = today.entries.last { entry in
            entry.date <= now && (entry.iqamah.map { $0 > now } ?? false)
        }

        // Before Fajr we are still in the night that began at yesterday's Maghrib.
        let beforeFajr = now < today.raw.fajr
        let night = (beforeFajr ? yesterday?.raw : today.raw).flatMap { SunnahTimes(from: $0) }
        let extras = Extras(ishraq: today.raw.sunrise.addingTimeInterval(ishraqOffset),
                            midnight: night?.middleOfTheNight,
                            lastThird: night?.lastThirdOfTheNight,
                            qibla: Qibla(coordinates: Coordinates(latitude: place.latitude, longitude: place.longitude)).direction)

        var ramadan: RamadanInfo?
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = place.timeZone
        let inRamadan = hijri.component(.month, from: now) == 9
        if settings.ramadanMode == "always" || (settings.ramadanMode == "auto" && inRamadan) {
            let target: (Bool, Date)?
            if beforeFajr {
                target = (false, today.raw.fajr)
            } else if now < today.raw.maghrib {
                target = (true, today.raw.maghrib)
            } else {
                target = tomorrowFajr.map { (false, $0.date) }
            }
            if let (isIftar, date) = target {
                ramadan = RamadanInfo(isIftar: isIftar, date: date, minutesLeft: minutes(from: now, to: date))
            }
        }

        func fasting(_ date: Date?) -> String? {
            date.flatMap { Fasting.reason(on: $0, timeZone: place.timeZone,
                                          monThu: settings.fastMonThu, whiteDays: settings.fastWhiteDays) }
        }

        return Snapshot(place: place, today: today.entries, next: next, current: current,
                        iqamahPending: pending,
                        iqamahMinutesLeft: pending?.iqamah.map { minutes(from: now, to: $0) } ?? 0,
                        window: window(now: now, yesterday: yesterday, today: today, tomorrow: tomorrow, settings: settings),
                        minutesLeft: minutes(from: now, to: next.date),
                        dayStart: cal.startOfDay(for: now),
                        dayKey: today.dayKey,
                        extras: extras, ramadan: ramadan,
                        fastingToday: fasting(now), fastingTomorrow: fasting(tomorrowDate))
    }

    /// Fajr lasts until sunrise, Dhuhr until Asr, Asr until Maghrib, Maghrib until Isha,
    /// and Isha until Islamic midnight (or Fajr, by preference). Sunrise to Dhuhr has no prayer.
    static func window(now: Date, yesterday: DayTimes?, today: DayTimes, tomorrow: DayTimes?, settings: AppSettings) -> PrayerWindow? {
        func ishaEnd(_ day: DayTimes, _ following: DayTimes?) -> Date? {
            settings.ishaEndsAtFajr ? following?.raw.fajr : SunnahTimes(from: day.raw)?.middleOfTheNight
        }
        var candidates: [(PrayerEntry, Date?, String)] = []
        if let yesterday { candidates.append((yesterday.entry(.isha), ishaEnd(yesterday, today), yesterday.dayKey)) }
        candidates += [
            (today.entry(.fajr), today.raw.sunrise, today.dayKey),
            (today.entry(.dhuhr), today.raw.asr, today.dayKey),
            (today.entry(.asr), today.raw.maghrib, today.dayKey),
            (today.entry(.maghrib), today.raw.isha, today.dayKey),
            (today.entry(.isha), ishaEnd(today, tomorrow), today.dayKey),
        ]
        for (entry, end, key) in candidates {
            if let end, entry.date <= now, now < end {
                return PrayerWindow(entry: entry, end: end, minutesLeft: minutes(from: now, to: end), dayKey: key)
            }
        }
        return nil
    }

    static func minutes(from now: Date, to date: Date) -> Int {
        max(Int((date.timeIntervalSince(now) / 60).rounded(.up)), 0)
    }
}

/// Recommended (sunnah) fasts.
enum Fasting {
    /// Returns an English key ("Monday", "Thursday" or "White day") or nil.
    /// Nothing in Ramadan, and nothing on days when fasting is not allowed (the Eids and Tashreeq).
    static func reason(on date: Date, timeZone: TimeZone, monThu: Bool, whiteDays: Bool) -> String? {
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = timeZone
        let month = hijri.component(.month, from: date), day = hijri.component(.day, from: date)
        if month == 9 { return nil }
        if month == 10 && day == 1 { return nil }
        if month == 12 && (10...13).contains(day) { return nil }

        if whiteDays && (13...15).contains(day) { return "White day" }
        if monThu {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = timeZone
            switch cal.component(.weekday, from: date) {
            case 2: return "Monday"
            case 5: return "Thursday"
            default: break
            }
        }
        return nil
    }
}

enum Names {
    static func name(_ entry: PrayerEntry, _ settings: AppSettings) -> String {
        if entry.isJumuah && settings.jumuah {
            return settings.arabic ? "الجمعة" : "Jumu'ah"
        }
        return entry.kind.name(arabic: settings.arabic)
    }
}

enum Format {
    private static var locale: Locale {
        L.arabic ? Locale(identifier: "ar@numbers=arab") : Locale(identifier: "en_US_POSIX")
    }

    /// Honours the 12/24-hour preference in AppSettings.
    static func time(_ date: Date, in tz: TimeZone) -> String {
        let twelveHour: Bool
        switch AppSettings.shared.timeFormat {
        case "12": twelveHour = true
        case "24": twelveHour = false
        default: twelveHour = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") ?? false
        }
        let f = DateFormatter()
        f.timeZone = tz
        f.locale = locale
        f.dateFormat = twelveHour ? "h:mm a" : "HH:mm"
        return f.string(from: date)
    }

    static func countdown(minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        let hours = L.arabic ? " س" : "h", mins = L.arabic ? " د" : "m"
        if h == 0 { return "\(L.n(m))\(mins)" }
        return m == 0 ? "\(L.n(h))\(hours)" : "\(L.n(h))\(hours) \(L.n(m))\(mins)"
    }

    static func gregorian(_ date: Date, in tz: TimeZone) -> String {
        let f = DateFormatter()
        f.timeZone = tz
        if L.arabic { f.locale = locale }
        f.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return f.string(from: date)
    }

    static func hijri(_ date: Date, in tz: TimeZone) -> String {
        var cal = Calendar(identifier: .islamicUmmAlQura)
        cal.timeZone = tz
        let f = DateFormatter()
        f.calendar = cal
        f.timeZone = tz
        if L.arabic { f.locale = locale }
        f.dateFormat = "d MMMM yyyy"
        return f.string(from: date)
    }

    static func dayKey(_ date: Date, in tz: TimeZone) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func compass(_ degrees: Double) -> String {
        let points = L.arabic
            ? ["شمال", "شمال شرق", "شرق", "جنوب شرق", "جنوب", "جنوب غرب", "غرب", "شمال غرب"]
            : ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let index = Int((degrees / 45).rounded()) % 8
        return "\(L.n(Int(degrees.rounded())))° \(points[(index + 8) % 8])"
    }
}
