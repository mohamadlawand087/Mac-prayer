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
        .frame(width: 310)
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
                VStack(spacing: 2) {
                    ForEach(snap.today) { row($0, snap) }
                    if !snap.today.contains(snap.next) {
                        // After Isha: tomorrow's Fajr is next.
                        row(snap.next, snap, suffix: settings.arabicNames ? " (غداً)" : " (tomorrow)", tickable: false)
                    }
                }
                .padding(8)
                if settings.showExtras {
                    Divider()
                    extras(snap)
                }
            } else {
                noLocation
            }
            Divider()
            HStack {
                Button("Settings…") { model.showingSettings = true }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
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
                    Text("\(streak)").font(.headline).monospacedDigit()
                    Text(streak == 1 ? "day streak" : "days streak")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .help("Days in a row with all five prayers ticked")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func ramadanBanner(_ info: RamadanInfo, _ snap: Snapshot) -> some View {
        HStack {
            Image(systemName: info.isIftar ? "sunset.fill" : "moon.stars.fill")
            Text(info.isIftar ? "Iftar in" : "Suhoor ends in")
            Text(Format.countdown(minutes: info.minutesLeft)).fontWeight(.semibold).monospacedDigit()
            Spacer()
            Text(Format.time(info.date, in: snap.place.timeZone)).monospacedDigit()
        }
        .font(.subheadline)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.orange.opacity(0.18)))
        .padding(.horizontal, 8)
        .padding(.top, 8)
    }

    private func row(_ entry: PrayerEntry, _ snap: Snapshot, suffix: String = "", tickable: Bool = true) -> some View {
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
                    .help(done ? "Marked as prayed" : "Mark as prayed")
                } else {
                    Image(systemName: "circle").hidden()
                }
            }
            Text(Names.name(entry, settings) + suffix)
                .fontWeight(isNext || isCurrent ? .semibold : .regular)
            if isNext {
                Text("in \(Format.countdown(minutes: snap.minutesLeft))")
                    .font(.caption)
                    .opacity(0.85)
            } else if isCurrent {
                Text("now").font(.caption).foregroundStyle(.red)
            }
            Spacer()
            Text(Format.time(entry.date, in: snap.place.timeZone))
                .monospacedDigit()
                .fontWeight(isNext ? .semibold : .regular)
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

    private func extras(_ snap: Snapshot) -> some View {
        let tz = snap.place.timeZone
        return VStack(spacing: 4) {
            extraRow("Ishraq", Format.time(snap.extras.ishraq, in: tz))
            if let midnight = snap.extras.midnight { extraRow("Midnight", Format.time(midnight, in: tz)) }
            if let lastThird = snap.extras.lastThird { extraRow("Last third of the night", Format.time(lastThird, in: tz)) }
            extraRow("Qibla", "\(Format.compass(snap.extras.qibla)) from north")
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

    private var noLocation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Location needed").font(.headline)
            Text(location.denied && settings.useAutoLocation
                 ? "Location access is off for PrayerBar. Turn it on in System Settings → Privacy & Security → Location Services, or choose a city in Settings."
                 : "Waiting for your location. You can also choose a city in Settings.")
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
                    Label("Back", systemImage: "chevron.left")
                }
                .buttonStyle(.borderless)
                Spacer()
                Text("Settings").font(.headline)
                Spacer()
                // Balances the Back button so the title stays centred.
                Label("Back", systemImage: "chevron.left").hidden()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    menuBarSection
                    colourSection
                    alertsSection
                    fridaySection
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
            Picker("Show", selection: $settings.showCountdown) {
                Text("Countdown").tag(true)
                Text("Time").tag(false)
            }
            .pickerStyle(.segmented)
            Toggle("Compact (hide prayer name)", isOn: $settings.compact)
            Toggle("Pulse in the last \(settings.pulseMinutes) min", isOn: $settings.pulse)
            if settings.pulse {
                Stepper("Pulse from \(settings.pulseMinutes) min before", value: $settings.pulseMinutes, in: 1...30)
            }
            Stepper(settings.nowMinutes == 0 ? "\"It's time\" state: off" : "Show \"now\" for \(settings.nowMinutes) min",
                    value: $settings.nowMinutes, in: 0...30)
        }
    }

    private var colourSection: some View {
        section("Colour, minutes before prayer") {
            Stepper("Green from \(settings.greenMinutes) min",
                    value: $settings.greenMinutes, in: settings.amberMinutes...240, step: 5)
            Stepper("Amber at \(settings.amberMinutes) min",
                    value: $settings.amberMinutes, in: settings.redMinutes...settings.greenMinutes, step: 5)
            Stepper("Red at \(settings.redMinutes) min",
                    value: $settings.redMinutes, in: 0...settings.amberMinutes, step: 5)
        }
    }

    private var alertsSection: some View {
        section("Notifications and adhan") {
            Toggle("Notify at prayer time", isOn: $settings.notifyAtTime)
            Stepper(settings.preReminderMinutes == 0 ? "Reminder before: off" : "Reminder \(settings.preReminderMinutes) min before",
                    value: $settings.preReminderMinutes, in: 0...60, step: 5)
            Toggle("Play adhan audio at prayer time", isOn: $settings.adhanAudio)
            if settings.adhanAudio {
                filePicker("Adhan", path: $settings.adhanFile, emptyLabel: "No file chosen")
                filePicker("Fajr adhan", path: $settings.fajrAdhanFile, emptyLabel: "Same as above")
                caption("No recording is bundled, so choose your own audio file. Click the menu bar item to stop playback.")
            }
            Button("Send a test alert") { model.sendTest?() }
        }
    }

    private var fridaySection: some View {
        section("Friday") {
            Toggle("Show Dhuhr as Jumu'ah on Fridays", isOn: $settings.jumuah)
            if settings.jumuah {
                Stepper(settings.jumuahReminderMinutes == 0 ? "Extra Jumu'ah reminder: off"
                        : "Jumu'ah reminder \(settings.jumuahReminderMinutes) min before",
                        value: $settings.jumuahReminderMinutes, in: 0...180, step: 15)
            }
        }
    }

    private var languageSection: some View {
        section("Language and format") {
            Picker("Prayer names", selection: $settings.arabicNames) {
                Text("English").tag(false)
                Text("العربية").tag(true)
            }
            .pickerStyle(.segmented)
            Picker("Clock", selection: $settings.timeFormat) {
                Text("System").tag("system")
                Text("12-hour").tag("12")
                Text("24-hour").tag("24")
            }
            .pickerStyle(.segmented)
        }
    }

    private var locationSection: some View {
        section("Location") {
            Toggle("Use my current location", isOn: $settings.useAutoLocation)
            if settings.useAutoLocation {
                caption(location.denied
                        ? "Location access is off. Allow it in System Settings → Privacy & Security → Location Services."
                        : settings.autoPlace.map { "Using \($0.name)" } ?? "Waiting for location…")
                Toggle("Tell me when I arrive in a new city", isOn: $settings.travelNotify)
            } else {
                HStack {
                    TextField("City, e.g. Manchester", text: $model.cityQuery)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(findCity)
                    Button(model.searching ? "…" : "Find", action: findCity)
                        .disabled(model.searching || model.cityQuery.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                caption(model.cityError ?? settings.manualPlace.map { "Using \($0.name)" } ?? "No city chosen yet.")
            }
        }
    }

    private var calculationSection: some View {
        section("Calculation") {
            Picker("Method", selection: $settings.method) {
                ForEach(calculationMethods, id: \.id) { Text($0.label).tag($0.id) }
            }
            Picker("Asr", selection: $settings.hanafiAsr) {
                Text("Standard (Shafi, Maliki, Hanbali)").tag(false)
                Text("Hanafi").tag(true)
            }
            caption("Adjust to match your mosque, in minutes:")
            ForEach(PrayerKind.allCases, id: \.rawValue) { kind in
                let value = settings.adjustments[kind.rawValue]
                Stepper("\(kind.name(arabic: false)): \(value > 0 ? "+" : "")\(value)",
                        value: $settings.adjustments[kind.rawValue], in: -60...60)
            }
        }
    }

    private var dropdownSection: some View {
        section("Dropdown") {
            Toggle("Ishraq, midnight, last third and Qibla", isOn: $settings.showExtras)
            Toggle("Prayer log (tick off prayers, streak)", isOn: $settings.prayerLog)
            Picker("Ramadan countdown", selection: $settings.ramadanMode) {
                Text("In Ramadan").tag("auto")
                Text("Always").tag("always")
                Text("Off").tag("off")
            }
        }
    }

    private var focusSection: some View {
        section("Focus during prayer") {
            caption("macOS doesn't let apps switch Focus directly. Create two shortcuts in the Shortcuts app that turn a Focus on and off, then enter their names here.")
            TextField("Shortcut to run at prayer time", text: $settings.focusShortcutOn)
                .textFieldStyle(.roundedBorder)
            TextField("Shortcut to run afterwards", text: $settings.focusShortcutOff)
                .textFieldStyle(.roundedBorder)
            Stepper("Afterwards = \(settings.focusMinutes) min later", value: $settings.focusMinutes, in: 5...60, step: 5)
        }
    }

    private var calendarSection: some View {
        section("Calendar") {
            Toggle("Add prayer times to Calendar", isOn: $settings.calendarSync)
            caption(model.calendarStatus
                    ?? "Keeps the next 7 days in a separate \"Prayer Times\" calendar. Turning this off leaves that calendar in place; delete it in Calendar to remove the events.")
        }
    }

    private var generalSection: some View {
        section("General") {
            Toggle("Open with ⌃⌥P from anywhere", isOn: $settings.hotkey)
            Toggle("Launch at login", isOn: $model.launchAtLogin)
                .onChange(of: model.launchAtLogin, perform: setLaunchAtLogin)
            if let err = model.loginError { caption(err) }
        }
    }

    // MARK: Helpers

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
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
                Button("Clear") { path.wrappedValue = "" }
            }
            Button("Choose…") {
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
                model.cityError = "Couldn't find \"\(query)\". Check the spelling and your internet connection."
            }
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        guard enabled != (SMAppService.mainApp.status == .enabled) else { return }
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            model.loginError = nil
        } catch {
            model.loginError = "Couldn't change the login item: \(error.localizedDescription)"
            model.launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
