import SwiftUI
import ServiceManagement
import UniformTypeIdentifiers

// Note: view state lives in ViewModel rather than @State, because the Command Line Tools
// toolchain (no full Xcode) cannot expand SwiftUI's @State macro.

struct RootView: View {
    @ObservedObject var model: ViewModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var location: LocationService
    @ObservedObject var log: PrayerLog

    var body: some View {
        Group {
            if model.showingSettings {
                SettingsView(model: model, settings: settings, location: location)
            } else {
                TimesView(model: model, settings: settings, location: location, log: log)
            }
        }
        .frame(width: 330)
        .environment(\.layoutDirection, settings.arabic ? .rightToLeft : .leftToRight)
        .environment(\.locale, settings.arabic ? Locale(identifier: "ar") : Locale.current)
    }
}

// MARK: - Today's times

struct TimesView: View {
    @ObservedObject var model: ViewModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var location: LocationService
    @ObservedObject var log: PrayerLog

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let snap = model.snapshot {
                header(snap)
                Divider()
                if let ramadan = snap.ramadan { ramadanBanner(ramadan, snap) }
                if let window = snap.window { windowBanner(window, snap) }
                VStack(spacing: 2) {
                    ForEach(snap.today) { row($0, snap) }
                    if !snap.today.contains(snap.next) {
                        // After Isha: tomorrow's Fajr is next.
                        row(snap.next, snap, suffix: " " + L.t("(tomorrow)"), tickable: false)
                    }
                }
                .padding(8)
                if snap.fastingToday != nil || snap.fastingTomorrow != nil { fasting(snap) }
                if settings.showExtras {
                    Divider()
                    extras(snap)
                }
            } else {
                noLocation
            }
            if settings.showTasbih {
                Divider()
                tasbih
            }
            Divider()
            HStack {
                Button(L.t("Settings…")) { model.showingSettings = true }
                Spacer()
                Button(L.t("Quit")) { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    private func header(_ snap: Snapshot) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(snap.place.name).font(.headline)
                Text("\(Format.gregorian(snap.dayStart, in: snap.place.timeZone)) · \(Format.hijri(snap.dayStart, in: snap.place.timeZone))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if settings.prayerLog {
                let streak = log.streak(today: snap.dayStart, timeZone: snap.place.timeZone)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(L.n(streak)).font(.headline).monospacedDigit()
                    Text(L.t(streak == 1 ? "day streak" : "days streak"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .help(L.t("Days in a row with all five prayers ticked"))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func banner<Content: View>(_ colour: Color, @ViewBuilder _ content: () -> Content) -> some View {
        HStack { content() }
            .font(.subheadline)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 6).fill(colour.opacity(0.18)))
            .padding(.horizontal, 8)
            .padding(.top, 8)
    }

    private func ramadanBanner(_ info: RamadanInfo, _ snap: Snapshot) -> some View {
        banner(.orange) {
            Image(systemName: info.isIftar ? "sunset.fill" : "moon.stars.fill")
            Text(L.t(info.isIftar ? "Iftar in" : "Suhoor ends in"))
            Text(Format.countdown(minutes: info.minutesLeft)).fontWeight(.semibold).monospacedDigit()
            Spacer()
            Text(Format.time(info.date, in: snap.place.timeZone)).monospacedDigit()
        }
    }

    /// How long is left to pray the current prayer.
    private func windowBanner(_ window: PrayerWindow, _ snap: Snapshot) -> some View {
        let done = settings.prayerLog && log.isDone(window.entry.kind, day: window.dayKey)
        return banner(done ? .green : .blue) {
            Image(systemName: done ? "checkmark.circle.fill" : "hourglass")
            if done {
                Text(L.t("%@ prayed", Names.name(window.entry, settings)))
            } else {
                Text(L.t("%@ time ends in", Names.name(window.entry, settings)))
                Text(Format.countdown(minutes: window.minutesLeft)).fontWeight(.semibold).monospacedDigit()
            }
            Spacer()
            Text(Format.time(window.end, in: snap.place.timeZone)).monospacedDigit()
        }
    }

    private func row(_ entry: PrayerEntry, _ snap: Snapshot, suffix: String = "", tickable: Bool = true) -> some View {
        let tz = snap.place.timeZone
        let isNext = entry == snap.next
        let isCurrent = entry == snap.current
        let passed = !isNext && entry.date <= Date()
        let canTick = settings.prayerLog && tickable && entry.kind.isPrayer && passed
        let done = log.isDone(entry.kind, day: snap.dayKey)
        return HStack(spacing: 8) {
            if settings.prayerLog {
                if canTick {
                    Button {
                        log.toggle(entry.kind, day: snap.dayKey)
                    } label: {
                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(done ? AnyShapeStyle(Color.green) : AnyShapeStyle(.secondary))
                    }
                    .buttonStyle(.plain)
                    .help(L.t(done ? "Marked as prayed" : "Mark as prayed"))
                } else {
                    Image(systemName: "circle").hidden()
                }
            }
            Text(Names.name(entry, settings) + suffix)
                .fontWeight(isNext || isCurrent ? .semibold : .regular)
            if isNext {
                Text(L.t("in %@", Format.countdown(minutes: snap.minutesLeft)))
                    .font(.caption)
                    .opacity(0.85)
            } else if isCurrent {
                Text(L.t("now")).font(.caption).foregroundStyle(.red)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 0) {
                Text(Format.time(entry.date, in: tz))
                    .monospacedDigit()
                    .fontWeight(isNext ? .semibold : .regular)
                if let iqamah = entry.iqamah {
                    Text(L.t("Iqamah %@", Format.time(iqamah, in: tz)))
                        .font(.caption2)
                        .monospacedDigit()
                        .opacity(0.8)
                }
            }
        }
        .foregroundStyle(isNext ? AnyShapeStyle(.white)
                         : AnyShapeStyle(passed && !isCurrent ? .secondary : .primary))
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isNext ? Color.accentColor : Color.clear)
        )
    }

    private func fasting(_ snap: Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let today = snap.fastingToday {
                Label(L.t("Fasting today: %@", L.t(today)), systemImage: "leaf.fill")
            }
            if let tomorrow = snap.fastingTomorrow {
                Label(L.t("Fasting tomorrow: %@", L.t(tomorrow)), systemImage: "leaf")
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func extras(_ snap: Snapshot) -> some View {
        let tz = snap.place.timeZone
        return VStack(spacing: 4) {
            extraRow(L.t("Ishraq"), Format.time(snap.extras.ishraq, in: tz))
            if let midnight = snap.extras.midnight { extraRow(L.t("Midnight"), Format.time(midnight, in: tz)) }
            if let lastThird = snap.extras.lastThird { extraRow(L.t("Last third of the night"), Format.time(lastThird, in: tz)) }
            extraRow(L.t("Qibla"), L.t("%@ from north", Format.compass(snap.extras.qibla)))
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func extraRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).monospacedDigit()
        }
    }

    private var tasbih: some View {
        HStack(spacing: 10) {
            Text(L.t("Tasbih")).font(.subheadline)
            // Position within the current set of 33.
            Text(L.t("%@ of 33", L.n(log.tasbih % 33)))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Spacer()
            Button {
                log.tasbih = 0
            } label: {
                Image(systemName: "arrow.counterclockwise")
            }
            .buttonStyle(.borderless)
            .help(L.t("Reset the counter"))
            .disabled(log.tasbih == 0)
            Button {
                log.tasbih += 1
            } label: {
                Text(L.n(log.tasbih)).monospacedDigit().frame(minWidth: 54)
            }
            .buttonStyle(.borderedProminent)
            .help(L.t("Click to count"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var noLocation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L.t("Location needed")).font(.headline)
            Text(location.denied && settings.useAutoLocation
                 ? L.t("Location access is off for PrayerBar. Turn it on in System Settings → Privacy & Security → Location Services, or choose a city in Settings.")
                 : L.t("Waiting for your location. You can also choose a city in Settings."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
    }
}

// MARK: - Settings

struct SettingsView: View {
    @ObservedObject var model: ViewModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var location: LocationService

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button {
                    model.showingSettings = false
                } label: {
                    Label(L.t("Back"), systemImage: "chevron.backward")
                }
                .buttonStyle(.borderless)
                Spacer()
                Text(L.t("Settings")).font(.headline)
                Spacer()
                // Balances the Back button so the title stays centred.
                Label(L.t("Back"), systemImage: "chevron.backward").hidden()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    menuBarSection
                    colourSection
                    alertsSection
                    iqamahSection
                    fridaySection
                    fastingSection
                    languageSection
                    locationSection
                    calculationSection
                    dropdownSection
                    focusSection
                    calendarSection
                    generalSection
                }
                .padding(14)
            }
            .frame(height: 480)
        }
    }

    private var menuBarSection: some View {
        section("Menu bar") {
            Picker(L.t("Count down to"), selection: $settings.menuBarMode) {
                Text(L.t("Next prayer")).tag("next")
                Text(L.t("End of current prayer")).tag("window")
            }
            if settings.menuBarMode == "window" {
                caption(L.t("Shows how long is left to pray the current prayer. Once you tick it as prayed, it goes back to the next prayer."))
                Picker(L.t("Isha ends at"), selection: $settings.ishaEndsAtFajr) {
                    Text(L.t("Midnight")).tag(false)
                    Text(L.t("Fajr")).tag(true)
                }
            }
            Picker(L.t("Show"), selection: $settings.showCountdown) {
                Text(L.t("Countdown")).tag(true)
                Text(L.t("Time")).tag(false)
            }
            .pickerStyle(.segmented)
            Toggle(L.t("Compact (hide prayer name)"), isOn: $settings.compact)
            Toggle(L.t("Pulse in the last minutes"), isOn: $settings.pulse)
            if settings.pulse {
                Stepper(L.t("Pulse from %@ min before", L.n(settings.pulseMinutes)), value: $settings.pulseMinutes, in: 1...30)
            }
            Stepper(settings.nowMinutes == 0 ? L.t("\"It's time\" state: off") : L.t("Show \"now\" for %@ min", L.n(settings.nowMinutes)),
                    value: $settings.nowMinutes, in: 0...30)
        }
    }

    private var colourSection: some View {
        section("Colour, minutes before") {
            Stepper(L.t("Green from %@ min", L.n(settings.greenMinutes)),
                    value: $settings.greenMinutes, in: settings.amberMinutes...240, step: 5)
            Stepper(L.t("Amber at %@ min", L.n(settings.amberMinutes)),
                    value: $settings.amberMinutes, in: settings.redMinutes...settings.greenMinutes, step: 5)
            Stepper(L.t("Red at %@ min", L.n(settings.redMinutes)),
                    value: $settings.redMinutes, in: 0...settings.amberMinutes, step: 5)
        }
    }

    private var alertsSection: some View {
        section("Notifications and adhan") {
            Toggle(L.t("Notify at prayer time"), isOn: $settings.notifyAtTime)
            Toggle(L.t("Tell me about alerts missed while asleep"), isOn: $settings.notifyMissed)
                .disabled(!settings.notifyAtTime)
            Stepper(settings.preReminderMinutes == 0 ? L.t("Reminder before: off") : L.t("Reminder %@ min before", L.n(settings.preReminderMinutes)),
                    value: $settings.preReminderMinutes, in: 0...60, step: 5)
            Toggle(L.t("Play adhan audio at prayer time"), isOn: $settings.adhanAudio)
            if settings.adhanAudio {
                filePicker(L.t("Adhan"), path: $settings.adhanFile, emptyLabel: L.t("No file chosen"))
                filePicker(L.t("Fajr adhan"), path: $settings.fajrAdhanFile, emptyLabel: L.t("Same as above"))
                caption(L.t("No recording is bundled, so choose your own audio file. Click the menu bar item to stop playback."))
            }
            Button(L.t("Send a test alert")) { model.sendTest?() }
        }
    }

    private var iqamahSection: some View {
        section("Iqamah") {
            Toggle(L.t("Show iqamah times"), isOn: $settings.iqamahEnabled)
            if settings.iqamahEnabled {
                caption(L.t("Minutes after the adhan, or a fixed mosque time as HH:mm (24-hour). After the adhan the menu bar counts down to the iqamah."))
                ForEach(PrayerKind.allCases.filter(\.isPrayer), id: \.rawValue) { kind in
                    let offset = settings.iqamahOffsets[kind.rawValue]
                    HStack {
                        Stepper("\(kind.name(arabic: settings.arabic)): " + (offset == 0 ? L.t("off") : "+\(L.n(offset))"),
                                value: $settings.iqamahOffsets[kind.rawValue], in: 0...90, step: 5)
                        TextField(L.t("or HH:mm"), text: $settings.iqamahFixed[kind.rawValue])
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 82)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
                Toggle(L.t("Notify at iqamah"), isOn: $settings.notifyIqamah)
            }
        }
    }

    private var fridaySection: some View {
        section("Friday") {
            Toggle(L.t("Show Dhuhr as Jumu'ah on Fridays"), isOn: $settings.jumuah)
            if settings.jumuah {
                Stepper(settings.jumuahReminderMinutes == 0 ? L.t("Extra Jumu'ah reminder: off")
                        : L.t("Jumu'ah reminder %@ min before", L.n(settings.jumuahReminderMinutes)),
                        value: $settings.jumuahReminderMinutes, in: 0...180, step: 15)
            }
        }
    }

    private var fastingSection: some View {
        section("Fasting reminders") {
            Toggle(L.t("Mondays and Thursdays"), isOn: $settings.fastMonThu)
            Toggle(L.t("White days (13th, 14th, 15th of the Hijri month)"), isOn: $settings.fastWhiteDays)
            caption(L.t("Reminds you the evening before, 20 minutes after Maghrib. Skips Ramadan, the Eids and the days of Tashreeq. Hijri dates follow the Umm al-Qura calendar and can differ from a local moon sighting by a day."))
        }
    }

    private var languageSection: some View {
        section("Language and format") {
            Picker(L.t("Language"), selection: $settings.arabic) {
                Text("English").tag(false)
                Text("العربية").tag(true)
            }
            .pickerStyle(.segmented)
            Picker(L.t("Clock"), selection: $settings.timeFormat) {
                Text(L.t("System")).tag("system")
                Text(L.t("12-hour")).tag("12")
                Text(L.t("24-hour")).tag("24")
            }
            .pickerStyle(.segmented)
        }
    }

    private var locationSection: some View {
        section("Location") {
            Toggle(L.t("Use my current location"), isOn: $settings.useAutoLocation)
            if settings.useAutoLocation {
                caption(location.denied
                        ? L.t("Location access is off. Allow it in System Settings → Privacy & Security → Location Services.")
                        : settings.autoPlace.map { L.t("Using %@", $0.name) } ?? L.t("Waiting for location…"))
                Toggle(L.t("Tell me when I arrive in a new city"), isOn: $settings.travelNotify)
            } else {
                HStack {
                    TextField(L.t("City, e.g. Manchester"), text: $model.cityQuery)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(findCity)
                    Button(model.searching ? "…" : L.t("Find"), action: findCity)
                        .disabled(model.searching || model.cityQuery.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                caption(model.cityError ?? settings.manualPlace.map { L.t("Using %@", $0.name) } ?? L.t("No city chosen yet."))
            }
        }
    }

    private var calculationSection: some View {
        section("Calculation") {
            Picker(L.t("Method"), selection: $settings.method) {
                ForEach(calculationMethods, id: \.id) { Text(L.t($0.label)).tag($0.id) }
            }
            Picker(L.t("Asr"), selection: $settings.hanafiAsr) {
                Text(L.t("Standard (Shafi, Maliki, Hanbali)")).tag(false)
                Text(L.t("Hanafi")).tag(true)
            }
            caption(L.t("Adjust to match your mosque, in minutes:"))
            ForEach(PrayerKind.allCases, id: \.rawValue) { kind in
                let value = settings.adjustments[kind.rawValue]
                Stepper("\(kind.name(arabic: settings.arabic)): \(value > 0 ? "+" : "")\(L.n(value))",
                        value: $settings.adjustments[kind.rawValue], in: -60...60)
            }
        }
    }

    private var dropdownSection: some View {
        section("Dropdown") {
            Toggle(L.t("Ishraq, midnight, last third and Qibla"), isOn: $settings.showExtras)
            Toggle(L.t("Prayer log (tick off prayers, streak)"), isOn: $settings.prayerLog)
            Toggle(L.t("Tasbih counter"), isOn: $settings.showTasbih)
            Picker(L.t("Ramadan countdown"), selection: $settings.ramadanMode) {
                Text(L.t("In Ramadan")).tag("auto")
                Text(L.t("Always")).tag("always")
                Text(L.t("Off")).tag("off")
            }
        }
    }

    private var focusSection: some View {
        section("Focus during prayer") {
            caption(L.t("macOS doesn't let apps switch Focus directly. Create two shortcuts in the Shortcuts app that turn a Focus on and off, then enter their names here."))
            TextField(L.t("Shortcut to run at prayer time"), text: $settings.focusShortcutOn)
                .textFieldStyle(.roundedBorder)
            TextField(L.t("Shortcut to run afterwards"), text: $settings.focusShortcutOff)
                .textFieldStyle(.roundedBorder)
            Stepper(L.t("Afterwards = %@ min later", L.n(settings.focusMinutes)), value: $settings.focusMinutes, in: 5...60, step: 5)
        }
    }

    private var calendarSection: some View {
        section("Calendar") {
            Toggle(L.t("Add prayer times to Calendar"), isOn: $settings.calendarSync)
            caption(model.calendarStatus
                    ?? L.t("Keeps the next 7 days in a separate \"Prayer Times\" calendar. Turning this off leaves that calendar in place; delete it in Calendar to remove the events."))
        }
    }

    private var generalSection: some View {
        section("General") {
            Toggle(L.t("Open with ⌃⌥P from anywhere"), isOn: $settings.hotkey)
            Toggle(L.t("Launch at login"), isOn: $model.launchAtLogin)
                .onChange(of: model.launchAtLogin, perform: setLaunchAtLogin)
            if let err = model.loginError { caption(err) }
        }
    }

    // MARK: Helpers

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L.t(title).uppercased())
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func filePicker(_ label: String, path: Binding<String>, emptyLabel: String) -> some View {
        HStack {
            Text(label)
            Text(path.wrappedValue.isEmpty ? emptyLabel : (path.wrappedValue as NSString).lastPathComponent)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            if !path.wrappedValue.isEmpty {
                Button(L.t("Clear")) { path.wrappedValue = "" }
            }
            Button(L.t("Choose…")) {
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.audio]
                panel.allowsMultipleSelection = false
                NSApp.activate(ignoringOtherApps: true)
                if panel.runModal() == .OK, let url = panel.url { path.wrappedValue = url.path }
            }
        }
    }

    private func findCity() {
        let query = model.cityQuery.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty, !model.searching else { return }
        model.searching = true
        model.cityError = nil
        location.lookup(city: query) { place in
            model.searching = false
            if let place {
                settings.manualPlace = place
                model.cityQuery = ""
            } else {
                model.cityError = L.t("Couldn't find \"%@\". Check the spelling and your internet connection.", query)
            }
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        guard enabled != (SMAppService.mainApp.status == .enabled) else { return }
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            model.loginError = nil
        } catch {
            model.loginError = L.t("Couldn't change the login item: %@", error.localizedDescription)
            model.launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
