// Draws the app icon (1024×1024 PNG). Run: swift scripts/make-icon.swift out.png
import AppKit

let size: CGFloat = 1024
let coral = NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1)
// Draw into an exact 1024×1024 bitmap (not screen-scaled), transparent background.
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// macOS-style rounded tile, dark like a MacBook keyboard deck.
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.45).cgColor)
NSColor(white: 0.12, alpha: 1).setFill()
tilePath.fill()
ctx.restoreGState()
NSGradient(starting: NSColor(white: 0.22, alpha: 1), ending: NSColor(white: 0.09, alpha: 1))!
    .draw(in: tilePath, angle: -90)

// Warm glow behind the critter.
NSGradient(colors: [coral.withAlphaComponent(0.35), coral.withAlphaComponent(0)])!
    .draw(fromCenter: NSPoint(x: 512, y: 600), radius: 0,
          toCenter: NSPoint(x: 512, y: 600), radius: 330, options: [])

// Pixel critter, traced from Claude Code's welcome-screen block characters.
let critter = [
    "..############..",
    "..##.######.##..",
    "################",
    "..############..",
    "...#.#....#.#...",
]
let pw: CGFloat = 34, ph: CGFloat = 68
let cols = CGFloat(critter[0].count)
let originX = 512 - pw * cols / 2
let topY: CGFloat = 790
coral.setFill()
for (r, row) in critter.enumerated() {
    for (c, ch) in row.enumerated() where ch == "#" {
        NSRect(x: originX + CGFloat(c) * pw, y: topY - CGFloat(r + 1) * ph, width: pw, height: ph).fill()
    }
}

// The Touch Bar: a glossy black OLED strip.
let bar = NSRect(x: 165, y: 250, width: 694, height: 118)
let barPath = NSBezierPath(roundedRect: bar, xRadius: 26, yRadius: 26)
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 30, color: coral.withAlphaComponent(0.35).cgColor)
NSColor.black.setFill()
barPath.fill()
ctx.restoreGState()
NSColor(white: 0.32, alpha: 1).setStroke()
barPath.lineWidth = 4
barPath.stroke()

// On the bar: a coral starburst, then a few button pills.
let star = NSPoint(x: 245, y: bar.midY)
let rays = NSBezierPath()
rays.lineWidth = 11
rays.lineCapStyle = .round
for i in 0..<10 {
    let a = CGFloat(i) / 10 * 2 * .pi + .pi / 2
    let len: CGFloat = i % 2 == 0 ? 40 : 31
    rays.move(to: star)
    rays.line(to: NSPoint(x: star.x + cos(a) * len, y: star.y + sin(a) * len))
}
coral.setStroke()
rays.stroke()

for (i, w) in [CGFloat(150), 120, 150].enumerated() {
    let x = 320 + CGFloat([0, 172, 314][i])
    let pill = NSBezierPath(roundedRect: NSRect(x: x, y: bar.midY - 26, width: w, height: 52), xRadius: 14, yRadius: 14)
    (i == 0 ? coral.withAlphaComponent(0.85) : NSColor(white: 0.27, alpha: 1)).setFill()
    pill.fill()
}

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
