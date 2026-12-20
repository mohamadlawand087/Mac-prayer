import XCTest
@testable import PrayerBar

/// Time, colour and menu bar logic. Run with:  swift test
/// (needs full Xcode for XCTest; set DEVELOPER_DIR if the shell points at the Command Line Tools).
final class PrayerBarTests: XCTestCase {
    let london = Place(name: "London", latitude: 51.5074, longitude: -0.1278, timeZoneID: "Europe/London")
    var tz: TimeZone { london.timeZone }
    var settings: AppSettings { .shared }
    var log: PrayerLog { .shared }

    override class func setUp() {
        // Never touch the real app's preferences.
        let suite = "app.prayerbar.tests"
        UserDefaults().removePersistentDomain(forName: suite)
        AppSettings.store = UserDefaults(suiteName: suite)!
    }

    override func setUp() {
        let s = settings
        s.useAutoLocation = false
        s.manualPlace = london
        s.method = "muslimWorldLeague"
        s.hanafiAsr = false
        s.adjustments = Array(repeating: 0, count: 6)
        s.arabic = false
        s.timeFormat = "24"
        s.jumuah = true
        s.showCountdown = true
        s.compact = false
        s.nowMinutes = 10
        s.menuBarMode = "next"
        s.ishaEndsAtFajr = false
        s.iqamahEnabled = false
        s.iqamahOffsets = [20, 0, 15, 15, 5, 15]
        s.iqamahFixed = Array(repeating: "", count: 6)
        s.ramadanMode = "auto"
        s.prayerLog = true
        s.fastMonThu = false
        s.fastWhiteDays = false
        s.greenMinutes = 60
        s.amberMinutes = 30
        s.redMinutes = 10
        log.days = [:]
    }

    /// A moment in London local time.
    func at(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        return cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }

    func clock(_ date: Date) -> String { Format.time(date, in: tz) }

    func snapshot(_ now: Date) -> Snapshot {
        PrayerEngine.snapshot(now: now, settings: settings)!
    }

    // MARK: Prayer times

    func testLondonTimesForAKnownDay() {
        // Sunday 20 December 2026. Sunrise and sunset are checkable against any almanac.
        let snap = snapshot(at(2026, 12, 20, 12, 30))
        XCTAssertEqual(snap.today.map(\.kind), PrayerKind.allCases)
        XCTAssertEqual(snap.today.map { clock($0.date) }, ["05:59", "08:03", "11:59", "13:37", "15:53", "17:51"])
    }

    func testTimesAreInOrder() {
        let dates = snapshot(at(2026, 6, 1, 12, 0)).today.map(\.date)
        XCTAssertEqual(dates, dates.sorted())
    }

    func testHanafiAsrIsLater() {
        let noon = at(2026, 12, 20, 12, 0)
        let standard = snapshot(noon).today[PrayerKind.asr.rawValue].date
        settings.hanafiAsr = true
        XCTAssertGreaterThan(snapshot(noon).today[PrayerKind.asr.rawValue].date, standard)
    }

    func testAdjustmentShiftsOnePrayer() {
        let noon = at(2026, 12, 20, 12, 0)
        let before = snapshot(noon).today
        settings.adjustments[PrayerKind.maghrib.rawValue] = 3
        let after = snapshot(noon).today
        XCTAssertEqual(after[4].date.timeIntervalSince(before[4].date), 180)
        XCTAssertEqual(after[3].date, before[3].date)
    }

    // MARK: Next prayer

    func testNextPrayerAndCountdown() {
        let snap = snapshot(at(2026, 12, 20, 12, 30))
        XCTAssertEqual(snap.next.kind, .asr)
        XCTAssertEqual(snap.minutesLeft, 67)
    }

    func testSunriseIsNeverNext() {
        // Between Fajr (05:59) and sunrise (08:03) the next prayer is Dhuhr.
        XCTAssertEqual(snapshot(at(2026, 12, 20, 7, 0)).next.kind, .dhuhr)
    }

    func testAfterIshaNextIsTomorrowsFajr() {
        let snap = snapshot(at(2026, 12, 20, 22, 0))
        XCTAssertEqual(snap.next.kind, .fajr)
        XCTAssertFalse(snap.today.contains(snap.next))
        XCTAssertEqual(Format.dayKey(snap.next.date, in: tz), "2026-12-21")
    }

    func testJumuahOnlyOnFriday() {
        let friday = snapshot(at(2026, 12, 18, 9, 0)).today[PrayerKind.dhuhr.rawValue]
        let sunday = snapshot(at(2026, 12, 20, 9, 0)).today[PrayerKind.dhuhr.rawValue]
        XCTAssertTrue(friday.isJumuah)
        XCTAssertFalse(sunday.isJumuah)
        XCTAssertEqual(Names.name(friday, settings), "Jumu'ah")
        settings.jumuah = false
        XCTAssertEqual(Names.name(friday, settings), "Dhuhr")
    }

    func testNowStateLastsForTheConfiguredMinutes() {
        XCTAssertEqual(snapshot(at(2026, 12, 20, 13, 40)).current?.kind, .asr)
        XCTAssertNil(snapshot(at(2026, 12, 20, 13, 50)).current)
        settings.nowMinutes = 0
        XCTAssertNil(snapshot(at(2026, 12, 20, 13, 40)).current)
    }

    // MARK: Current prayer window

    func testWindowEndsAtTheNextBoundary() {
        let fajr = snapshot(at(2026, 12, 20, 7, 0)).window
        XCTAssertEqual(fajr?.entry.kind, .fajr)
        XCTAssertEqual(fajr.map { clock($0.end) }, "08:03")          // sunrise

        XCTAssertNil(snapshot(at(2026, 12, 20, 9, 0)).window)          // sunrise to Dhuhr: no prayer

        let asr = snapshot(at(2026, 12, 20, 14, 0)).window
        XCTAssertEqual(asr?.entry.kind, .asr)
        XCTAssertEqual(asr.map { clock($0.end) }, "15:53")           // Maghrib
        XCTAssertEqual(asr?.minutesLeft, 113)
    }

    func testIshaWindowEndsAtMidnightOrFajr() {
        let evening = snapshot(at(2026, 12, 20, 20, 0)).window
        XCTAssertEqual(evening?.entry.kind, .isha)
        XCTAssertEqual(evening.map { clock($0.end) }, "22:56")        // Islamic midnight
        XCTAssertNil(snapshot(at(2026, 12, 21, 1, 0)).window)

        settings.ishaEndsAtFajr = true
        let late = snapshot(at(2026, 12, 21, 1, 0)).window
        XCTAssertEqual(late?.entry.kind, .isha)
        XCTAssertEqual(late?.dayKey, "2026-12-20", "after midnight, Isha still belongs to yesterday's log")
    }

    // MARK: Iqamah

    func testIqamahOffsetAndFixedTime() {
        settings.iqamahEnabled = true
        var asr = snapshot(at(2026, 12, 20, 12, 0)).today[PrayerKind.asr.rawValue]
        XCTAssertEqual(asr.iqamah.map(clock), "13:52")                // 13:37 + 15

        settings.iqamahFixed[PrayerKind.asr.rawValue] = "14:00"
        asr = snapshot(at(2026, 12, 20, 12, 0)).today[PrayerKind.asr.rawValue]
        XCTAssertEqual(asr.iqamah.map(clock), "14:00")

        // A fixed time before the adhan is a stale timetable: fall back to the offset.
        settings.iqamahFixed[PrayerKind.asr.rawValue] = "13:00"
        asr = snapshot(at(2026, 12, 20, 12, 0)).today[PrayerKind.asr.rawValue]
        XCTAssertEqual(asr.iqamah.map(clock), "13:52")

        XCTAssertNil(snapshot(at(2026, 12, 20, 12, 0)).today[PrayerKind.sunrise.rawValue].iqamah)
    }

    func testIqamahPendingBetweenAdhanAndIqamah() {
        settings.iqamahEnabled = true
        let during = snapshot(at(2026, 12, 20, 13, 45))
        XCTAssertEqual(during.iqamahPending?.kind, .asr)
        XCTAssertEqual(during.iqamahMinutesLeft, 7)
        XCTAssertNil(snapshot(at(2026, 12, 20, 13, 55)).iqamahPending)
        XCTAssertNil(snapshot(at(2026, 12, 20, 13, 30)).iqamahPending)
    }

    // MARK: Menu bar text

    func bar(_ now: Date) -> BarDisplay {
        MenuBar.display(snapshot(now), now: now, settings: settings, log: log)
    }

    func testMenuBarNextPrayer() {
        XCTAssertEqual(bar(at(2026, 12, 20, 12, 30)).text, "Asr in 1h 7m")
        settings.showCountdown = false
        XCTAssertEqual(bar(at(2026, 12, 20, 12, 30)).text, "Asr 13:37")
        settings.compact = true
        XCTAssertEqual(bar(at(2026, 12, 20, 12, 30)).text, "13:37")
    }

    func testMenuBarNowThenIqamahTakePriority() {
        var b = bar(at(2026, 12, 20, 13, 40))
        XCTAssertEqual(b.text, "Asr now")
        XCTAssertTrue(b.alwaysRed)

        settings.iqamahEnabled = true
        b = bar(at(2026, 12, 20, 13, 40))
        XCTAssertEqual(b.text, "Asr iqamah in 12m")
        XCTAssertTrue(b.alwaysRed)
    }

    func testMenuBarWindowModeFallsBackOncePrayed() {
        settings.menuBarMode = "window"
        let now = at(2026, 12, 20, 14, 30)
        let b = bar(now)
        XCTAssertEqual(b.text, "Asr 1h 23m left")
        XCTAssertEqual(b.colourMinutes, 83, accuracy: 0.01)

        log.mark(.asr, day: "2026-12-20")
        XCTAssertEqual(bar(now).text, "Maghrib in 1h 23m")
    }

    func testMenuBarArabic() {
        settings.arabic = true
        XCTAssertEqual(bar(at(2026, 12, 20, 12, 30)).text, "العصر بعد ١ س ٧ د")
        XCTAssertEqual(Format.time(at(2026, 12, 20, 13, 37), in: tz), "١٣:٣٧")
    }

    // MARK: Colour

    func testColourThresholds() {
        func c(_ m: Double) -> NSColor? { Urgency.color(minutesLeft: m, green: 60, amber: 30, red: 10) }
        XCTAssertNil(c(61), "plain text when the prayer is far off")
        XCTAssertEqual(c(60), Urgency.green)
        XCTAssertEqual(c(30), Urgency.amber)
        XCTAssertEqual(c(10), Urgency.red)
        XCTAssertEqual(c(0), Urgency.red)
        XCTAssertEqual(c(-5), Urgency.red)
    }

    func testColourBlendsBetweenThresholds() throws {
        let mid = try XCTUnwrap(Urgency.color(minutesLeft: 45, green: 60, amber: 30, red: 10))
        XCTAssertEqual(mid.redComponent, (Urgency.green.redComponent + Urgency.amber.redComponent) / 2, accuracy: 0.02)
        // Every minute inside the range has a colour, and it never jumps: neighbours stay close.
        let colours = stride(from: 60.0, through: 0, by: -1).compactMap {
            Urgency.color(minutesLeft: $0, green: 60, amber: 30, red: 10)
        }
        XCTAssertEqual(colours.count, 61)
        for (x, y) in zip(colours, colours.dropFirst()) {
            XCTAssertLessThan(abs(x.redComponent - y.redComponent), 0.05)
            XCTAssertLessThan(abs(x.greenComponent - y.greenComponent), 0.05)
        }
    }

    func testColourWithEqualThresholdsDoesNotDivideByZero() {
        XCTAssertEqual(Urgency.color(minutesLeft: 20, green: 20, amber: 20, red: 20), Urgency.red)
        XCTAssertNil(Urgency.color(minutesLeft: 21, green: 20, amber: 20, red: 20))
    }

    // MARK: Missed alerts

    func testMissedAlertsAfterSleep() {
        let today = snapshot(at(2026, 12, 20, 12, 0)).today
        // Asleep from 11:00 to 16:30: Dhuhr, Asr and Maghrib came in. Sunrise is never reported.
        let missed = Events.missed(today, after: at(2026, 12, 20, 11, 0), now: at(2026, 12, 20, 16, 30))
        XCTAssertEqual(missed.map(\.kind), [.dhuhr, .asr, .maghrib])
        // Asleep from 07:00 to 09:00 covers only sunrise.
        XCTAssertTrue(Events.missed(today, after: at(2026, 12, 20, 7, 0), now: at(2026, 12, 20, 9, 0)).isEmpty)
        // A prayer under 90 seconds old is left to the normal on-time alert.
        let justNow = today[PrayerKind.asr.rawValue].date.addingTimeInterval(30)
        XCTAssertTrue(Events.missed(today, after: at(2026, 12, 20, 13, 0), now: justNow).isEmpty)
    }

    // MARK: Fasting

    func testFastingDays() {
        func reason(_ y: Int, _ m: Int, _ d: Int, monThu: Bool = true, white: Bool = true) -> String? {
            Fasting.reason(on: at(y, m, d, 12, 0), timeZone: tz, monThu: monThu, whiteDays: white)
        }
        XCTAssertEqual(reason(2026, 12, 21), "Monday")
        XCTAssertEqual(reason(2026, 12, 17), "Thursday")
        XCTAssertEqual(reason(2026, 12, 24), "White day", "Thursday 15 Rajab: the white day wins")
        XCTAssertEqual(reason(2026, 12, 24, white: false), "Thursday")
        XCTAssertNil(reason(2026, 12, 20), "Sunday 11 Rajab is neither")
        XCTAssertEqual(reason(2026, 12, 22), "White day", "13 Rajab 1448")
        XCTAssertNil(reason(2026, 12, 22, white: false), "a Tuesday with white days switched off")
        XCTAssertNil(reason(2026, 12, 21, monThu: false, white: false))
    }

    func testNoFastingRemindersInRamadan() {
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = tz
        // Find the Mondays and Thursdays of Ramadan 1448 and check none is offered.
        let start = hijri.date(from: DateComponents(year: 1448, month: 9, day: 1, hour: 12))!
        for offset in 0..<29 {
            let day = start.addingTimeInterval(TimeInterval(offset * 86400))
            XCTAssertNil(Fasting.reason(on: day, timeZone: tz, monThu: true, whiteDays: true))
        }
        // Eid al-Fitr and the days of Tashreeq too.
        let eid = hijri.date(from: DateComponents(year: 1448, month: 10, day: 1, hour: 12))!
        XCTAssertNil(Fasting.reason(on: eid, timeZone: tz, monThu: true, whiteDays: true))
        let tashreeq = hijri.date(from: DateComponents(year: 1448, month: 12, day: 13, hour: 12))!
        XCTAssertNil(Fasting.reason(on: tashreeq, timeZone: tz, monThu: true, whiteDays: true))
    }

    // MARK: Prayer log

    func testStreak() {
        let all = PrayerKind.allCases.filter(\.isPrayer).map(\.rawValue)
        let today = at(2026, 12, 20, 12, 0)
        XCTAssertEqual(log.streak(today: today, timeZone: tz), 0)

        log.days = ["2026-12-18": all, "2026-12-19": all]
        XCTAssertEqual(log.streak(today: today, timeZone: tz), 2, "an unfinished today does not break the streak")

        log.days["2026-12-20"] = all
        XCTAssertEqual(log.streak(today: today, timeZone: tz), 3)

        log.days["2026-12-19"] = [0, 2, 3]
        XCTAssertEqual(log.streak(today: today, timeZone: tz), 1, "a gap resets it")
    }

    func testMarkNeverUnticks() {
        log.mark(.asr, day: "2026-12-20")
        log.mark(.asr, day: "2026-12-20")
        XCTAssertTrue(log.isDone(.asr, day: "2026-12-20"))
        log.toggle(.asr, day: "2026-12-20")
        XCTAssertFalse(log.isDone(.asr, day: "2026-12-20"))
    }

    // MARK: Formatting and translation

    func testCountdownFormat() {
        XCTAssertEqual(Format.countdown(minutes: 0), "0m")
        XCTAssertEqual(Format.countdown(minutes: 59), "59m")
        XCTAssertEqual(Format.countdown(minutes: 60), "1h")
        XCTAssertEqual(Format.countdown(minutes: 72), "1h 12m")
    }

    func testTwelveHourClock() {
        settings.timeFormat = "12"
        XCTAssertEqual(Format.time(at(2026, 12, 20, 13, 37), in: tz), "1:37 PM")
    }

    func testTranslationFillsPlaceholdersInOrder() {
        XCTAssertEqual(L.t("%@ in %@", "Asr", "5m"), "Asr in 5m")
        XCTAssertEqual(L.t("no placeholders"), "no placeholders")
        settings.arabic = true
        XCTAssertEqual(L.t("Quit"), "إنهاء")
        XCTAssertEqual(L.t("an untranslated key"), "an untranslated key")
        XCTAssertEqual(L.n(1448), "١٤٤٨")
    }

    func testEveryArabicStringKeepsItsPlaceholders() {
        for (english, arabic) in L.ar {
            XCTAssertEqual(english.components(separatedBy: "%@").count, arabic.components(separatedBy: "%@").count,
                           "placeholder count differs for: \(english)")
        }
    }
}
