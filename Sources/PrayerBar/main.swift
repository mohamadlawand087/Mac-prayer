import AppKit

// Debug aid: `PrayerBar --print <lat> <lon> <timezone-id>` prints today's times and exits.
let args = CommandLine.arguments
if let i = args.firstIndex(of: "--print"), args.count >= i + 4,
   let lat = Double(args[i + 1]), let lon = Double(args[i + 2]) {
    let place = Place(name: "CLI", latitude: lat, longitude: lon, timeZoneID: args[i + 3])
    let now = Date()
    AppSettings.store = UserDefaults(suiteName: "app.prayerbar.debug") ?? .standard
    let settings = AppSettings.shared
    settings.useAutoLocation = false
    settings.manualPlace = place
    settings.ramadanMode = "always"
    guard let snap = PrayerEngine.snapshot(now: now, settings: settings) else { print("no times"); exit(1) }
    func row(_ label: String, _ date: Date?) {
        print(label.padding(toLength: 11, withPad: " ", startingAt: 0), date.map { Format.time($0, in: place.timeZone) } ?? "-")
    }
    settings.iqamahEnabled = true
    for entry in snap.today {
        row(Names.name(entry, settings), entry.date)
        if let iqamah = entry.iqamah { row("  iqamah", iqamah) }
    }
    if let w = snap.window { print("Window     ", Names.name(w.entry, settings), "ends in", Format.countdown(minutes: w.minutesLeft)) }
    print("Menu bar   ", MenuBar.display(snap, now: now, settings: settings, log: .shared).text)
    row("Ishraq", snap.extras.ishraq)
    row("Midnight", snap.extras.midnight)
    row("Last third", snap.extras.lastThird)
    print("Qibla      ", Format.compass(snap.extras.qibla))
    print("Next       ", Names.name(snap.next, settings), "in", Format.countdown(minutes: snap.minutesLeft))
    if let r = snap.ramadan { print(r.isIftar ? "Iftar in   " : "Suhoor ends", Format.countdown(minutes: r.minutesLeft)) }
    print(Format.gregorian(now, in: place.timeZone), "·", Format.hijri(now, in: place.timeZone))
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
