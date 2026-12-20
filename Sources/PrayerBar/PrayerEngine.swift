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

/// Everything the UI needs for one moment in time.
struct Snapshot: Equatable {
    let place: Place
    let today: [PrayerEntry]
    let next: PrayerEntry
    /// The prayer whose time has just come in, while the "it's time" state lasts.
    let current: PrayerEntry?
    /// Whole minutes until `next`, rounded up.
    let minutesLeft: Int
    /// Start of the day `today` describes, used to notice date rollover.
    let dayStart: Date
    let dayKey: String
    let extras: Extras
    let ramadan: RamadanInfo?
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
}

enum PrayerEngine {
    /// Minutes after sunrise at which Ishraq is shown.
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
        return DayTimes(entries: [
            PrayerEntry(kind: .fajr, date: t.fajr),
            PrayerEntry(kind: .sunrise, date: t.sunrise),
            PrayerEntry(kind: .dhuhr, date: t.dhuhr, isJumuah: isFriday),
            PrayerEntry(kind: .asr, date: t.asr),
            PrayerEntry(kind: .maghrib, date: t.maghrib),
            PrayerEntry(kind: .isha, date: t.isha),
        ], raw: t)
    }

    static func snapshot(now: Date, settings: AppSettings) -> Snapshot? {
        guard let place = settings.activePlace,
              let today = day(on: now, place: place, settings: settings) else { return nil }

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = place.timeZone
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now).flatMap { day(on: $0, place: place, settings: settings) }
        let yesterday = cal.date(byAdding: .day, value: -1, to: now).flatMap { day(on: $0, place: place, settings: settings) }

        let tomorrowFajr = tomorrow?.entries.first { $0.kind == .fajr }
        guard let next = today.entries.first(where: { $0.kind.isPrayer && $0.date > now }) ?? tomorrowFajr else { return nil }

        let window = TimeInterval(settings.nowMinutes * 60)
        let current = today.entries.last { $0.kind.isPrayer && $0.date <= now && now.timeIntervalSince($0.date) < window }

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

        return Snapshot(place: place, today: today.entries, next: next, current: current,
                        minutesLeft: minutes(from: now, to: next.date),
                        dayStart: cal.startOfDay(for: now),
                        dayKey: Format.dayKey(now, in: place.timeZone),
                        extras: extras, ramadan: ramadan)
    }

    private static func minutes(from now: Date, to date: Date) -> Int {
        max(Int((date.timeIntervalSince(now) / 60).rounded(.up)), 0)
    }
}

enum Names {
    static func name(_ entry: PrayerEntry, _ settings: AppSettings) -> String {
        if entry.isJumuah && settings.jumuah {
            return settings.arabicNames ? "الجمعة" : "Jumu'ah"
        }
        return entry.kind.name(arabic: settings.arabicNames)
    }
}

enum Format {
    /// Honours the 12/24-hour preference in AppSettings.
    static func time(_ date: Date, in tz: TimeZone) -> String {
        let f = DateFormatter()
        f.timeZone = tz
        switch AppSettings.shared.timeFormat {
        case "12":
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "h:mm a"
        case "24":
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "HH:mm"
        default:
            f.timeStyle = .short
            f.dateStyle = .none
        }
        return f.string(from: date)
    }

    static func countdown(minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "\(m)m" }
        return m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }

    static func gregorian(_ date: Date, in tz: TimeZone) -> String {
        let f = DateFormatter()
        f.timeZone = tz
        f.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return f.string(from: date)
    }

    static func hijri(_ date: Date, in tz: TimeZone) -> String {
        var cal = Calendar(identifier: .islamicUmmAlQura)
        cal.timeZone = tz
        let f = DateFormatter()
        f.calendar = cal
        f.timeZone = tz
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
        let points = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let index = Int((degrees / 45).rounded()) % 8
        return "\(Int(degrees.rounded()))° \(points[(index + 8) % 8])"
    }
}
