import AppKit

/// What the menu bar item should say, before it is turned into pixels.
struct BarDisplay: Equatable {
    let text: String
    /// Minutes that drive the colour (to the next adhan, or to the end of the current prayer).
    let colourMinutes: Double
    /// Iqamah countdown and the "now" state are always red and never pulse.
    let alwaysRed: Bool
}

enum MenuBar {
    /// Priority: iqamah countdown, then "now", then the current prayer's window (if that mode is on
    /// and the prayer is not ticked off yet), then the next prayer.
    static func display(_ snap: Snapshot, now: Date, settings: AppSettings, log: PrayerLog) -> BarDisplay {
        let tz = snap.place.timeZone

        if let pending = snap.iqamahPending, let iqamah = pending.iqamah {
            let value = settings.showCountdown ? Format.countdown(minutes: snap.iqamahMinutesLeft) : Format.time(iqamah, in: tz)
            let text = settings.compact ? value
                : L.t(settings.showCountdown ? "%@ iqamah in %@" : "%@ iqamah %@", Names.name(pending, settings), value)
            return BarDisplay(text: text, colourMinutes: 0, alwaysRed: true)
        }

        if let current = snap.current {
            return BarDisplay(text: L.t("%@ now", Names.name(current, settings)), colourMinutes: 0, alwaysRed: true)
        }

        if settings.menuBarMode == "window", let window = snap.window,
           !(settings.prayerLog && log.isDone(window.entry.kind, day: window.dayKey)) {
            let name = Names.name(window.entry, settings)
            let value = settings.showCountdown ? Format.countdown(minutes: window.minutesLeft) : Format.time(window.end, in: tz)
            let text = settings.compact ? value : L.t(settings.showCountdown ? "%@ %@ left" : "%@ until %@", name, value)
            return BarDisplay(text: text, colourMinutes: window.end.timeIntervalSince(now) / 60, alwaysRed: false)
        }

        let name = Names.name(snap.next, settings)
        let value = settings.showCountdown ? Format.countdown(minutes: snap.minutesLeft) : Format.time(snap.next.date, in: tz)
        let text = settings.compact ? value : (settings.showCountdown ? L.t("%@ in %@", name, value) : "\(name) \(value)")
        return BarDisplay(text: text, colourMinutes: snap.next.date.timeIntervalSince(now) / 60, alwaysRed: false)
    }
}

enum Events {
    /// Prayers whose time came in while nothing was ticking (the Mac was asleep).
    /// Anything under 90 seconds old is left to the normal on-time alert.
    static func missed(_ entries: [PrayerEntry], after lastTick: Date, now: Date) -> [PrayerEntry] {
        entries.filter { $0.kind.isPrayer && $0.date > lastTick && now.timeIntervalSince($0.date) >= 90 }
    }
}

/// Maps "minutes left" to a colour.
enum Urgency {
    static let green = NSColor(srgbRed: 0.18, green: 0.62, blue: 0.32, alpha: 1)
    static let amber = NSColor(srgbRed: 0.96, green: 0.66, blue: 0.12, alpha: 1)
    static let red = NSColor(srgbRed: 0.85, green: 0.18, blue: 0.17, alpha: 1)

    /// nil = far away, draw the plain menu bar text.
    /// Otherwise green at the first threshold, blending to amber at the second and red at the third.
    static func color(minutesLeft m: Double, settings: AppSettings) -> NSColor? {
        color(minutesLeft: m, green: Double(settings.greenMinutes), amber: Double(settings.amberMinutes), red: Double(settings.redMinutes))
    }

    static func color(minutesLeft m: Double, green g: Double, amber a: Double, red r: Double) -> NSColor? {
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

    /// `dim` is the "off" half of the pulse: the fill darkens, the text stays readable.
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
