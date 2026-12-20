// Draws the PrayerBar app icon and writes Resources/AppIcon.icns.
// Run from the project root:  swift scripts/make-icon.swift
import AppKit

let size: CGFloat = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r, g, b, a])!
}
func mix(_ x: [CGFloat], _ y: [CGFloat], _ t: CGFloat) -> CGColor {
    rgb(x[0] + (y[0] - x[0]) * t, x[1] + (y[1] - x[1]) * t, x[2] + (y[2] - x[2]) * t)
}

// Background: the standard macOS rounded square, night-sky gradient, soft drop shadow.
let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
let platePath = CGPath(roundedRect: plate, cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0, 0, 0, 0.35))
ctx.addPath(platePath)
ctx.setFillColor(rgb(0.05, 0.10, 0.17))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(platePath)
ctx.clip()
let sky = CGGradient(colorsSpace: space, colors: [rgb(0.11, 0.24, 0.36), rgb(0.04, 0.08, 0.15)] as CFArray,
                     locations: [0, 1])!
ctx.drawLinearGradient(sky, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
// A faint glow behind the moon.
let glow = CGGradient(colorsSpace: space, colors: [rgb(0.98, 0.84, 0.50, 0.16), rgb(0.98, 0.84, 0.50, 0)] as CFArray,
                      locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 512), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 512), endRadius: 330, options: [])
ctx.restoreGState()

// Countdown ring: a 270° gauge running clockwise from green through amber to red.
let centre = CGPoint(x: 512, y: 512)
let radius: CGFloat = 282, width: CGFloat = 46
let startAngle: CGFloat = 225, sweep: CGFloat = 270
func rad(_ degrees: CGFloat) -> CGFloat { degrees * .pi / 180 }

ctx.setLineWidth(width)
ctx.setLineCap(.round)
ctx.setStrokeColor(rgb(1, 1, 1, 0.07))
ctx.addArc(center: centre, radius: radius, startAngle: rad(startAngle), endAngle: rad(startAngle - sweep), clockwise: true)
ctx.strokePath()

let green: [CGFloat] = [0.22, 0.74, 0.42], amber: [CGFloat] = [0.98, 0.71, 0.16], red: [CGFloat] = [0.91, 0.26, 0.21]
let steps = 270
for i in 0..<steps {
    let t = CGFloat(i) / CGFloat(steps - 1)
    let colour = t < 0.5 ? mix(green, amber, t * 2) : mix(amber, red, (t - 0.5) * 2)
    let a0 = startAngle - sweep * CGFloat(i) / CGFloat(steps)
    let a1 = startAngle - sweep * CGFloat(i + 1) / CGFloat(steps) - 0.4   // slight overlap hides seams
    ctx.setStrokeColor(colour)
    ctx.setLineCap(i == 0 || i == steps - 1 ? .round : .butt)
    ctx.addArc(center: centre, radius: radius, startAngle: rad(a0), endAngle: rad(a1), clockwise: true)
    ctx.strokePath()
}

// Crescent moon: a gold disc with an offset disc cut out of it.
let moonCentre = CGPoint(x: 494, y: 506)
let moonRadius: CGFloat = 158
ctx.saveGState()
let cut = CGMutablePath()
cut.addRect(CGRect(x: 0, y: 0, width: size, height: size))
cut.addEllipse(in: CGRect(x: moonCentre.x + 62 - 132, y: moonCentre.y + 34 - 132, width: 264, height: 264))
ctx.addPath(cut)
ctx.clip(using: .evenOdd)
ctx.addEllipse(in: CGRect(x: moonCentre.x - moonRadius, y: moonCentre.y - moonRadius,
                          width: moonRadius * 2, height: moonRadius * 2))
ctx.clip()
let gold = CGGradient(colorsSpace: space, colors: [rgb(1.0, 0.91, 0.66), rgb(0.96, 0.76, 0.38)] as CFArray,
                      locations: [0, 1])!
ctx.drawLinearGradient(gold, start: CGPoint(x: 400, y: 664), end: CGPoint(x: 560, y: 348), options: [])
ctx.restoreGState()

// A small four-point star in the crescent's opening.
let star = CGPoint(x: 590, y: 556), long: CGFloat = 40, short: CGFloat = 11
let starPath = CGMutablePath()
for k in 0..<8 {
    let r = k % 2 == 0 ? long : short
    let a = CGFloat(k) * .pi / 4 + .pi / 2
    let p = CGPoint(x: star.x + cos(a) * r, y: star.y + sin(a) * r)
    if k == 0 { starPath.move(to: p) } else { starPath.addLine(to: p) }
}
starPath.closeSubpath()
ctx.addPath(starPath)
ctx.setFillColor(rgb(1.0, 0.93, 0.74))
ctx.fillPath()

// Export every size macOS wants, then pack them into an .icns.
let master = ctx.makeImage()!
let fm = FileManager.default
let iconset = fm.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)

func write(_ pixels: Int, _ name: String) throws {
    let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.draw(master, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
    let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
    try rep.representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(name))
}
for base in [16, 32, 128, 256, 512] {
    try write(base, "icon_\(base)x\(base).png")
    try write(base * 2, "icon_\(base)x\(base)@2x.png")
}

let out = URL(fileURLWithPath: "Resources/AppIcon.icns")
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", out.path]
try iconutil.run()
iconutil.waitUntilExit()

// Optional: also save the 1024 px PNG, e.g.  swift scripts/make-icon.swift docs/icon.png
if CommandLine.arguments.count > 1 {
    let png = URL(fileURLWithPath: CommandLine.arguments[1])
    try? fm.removeItem(at: png)
    try fm.copyItem(at: iconset.appendingPathComponent("icon_512x512@2x.png"), to: png)
}
