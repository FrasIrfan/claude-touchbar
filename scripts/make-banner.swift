// Draws the README banner (docs/images/banner.png): a terminal window with the pixel Claude.
// Run: swift scripts/make-banner.swift docs/images/banner.png
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/images/banner.png"
let W: CGFloat = 1800, H: CGFloat = 560
let coral = NSColor(srgbRed: 0xD9/255, green: 0x77/255, blue: 0x57/255, alpha: 1)
// Same shape as the idle icon in ClaudeGlyphView.swift.
let critter = ["..############..", "..##.######.##..", "################", "..############..", "...#.#....#.#..."]

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

func text(_ s: String, _ font: NSFont, _ color: NSColor, kern: CGFloat = 0) -> NSAttributedString {
    NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .kern: kern])
}
func mono(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont { .monospacedSystemFont(ofSize: size, weight: weight) }

// Window.
let card = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: W, height: H), xRadius: 36, yRadius: 36)
NSGradient(starting: NSColor(srgbRed: 0.08, green: 0.07, blue: 0.07, alpha: 1),
           ending: NSColor(srgbRed: 0.03, green: 0.03, blue: 0.03, alpha: 1))!.draw(in: card, angle: -90)
card.addClip()
NSColor(white: 1, alpha: 0.05).setFill()
NSRect(x: 0, y: H - 64, width: W, height: 64).fill()
for (i, c) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() {
    c.withAlphaComponent(0.85).setFill()
    NSBezierPath(ovalIn: NSRect(x: 34 + CGFloat(i) * 34, y: H - 44, width: 22, height: 22)).fill()
}
let titleBar = text("~/your-project — claude", mono(22, .regular), NSColor(white: 0.5, alpha: 1))
titleBar.draw(at: NSPoint(x: (W - titleBar.size().width) / 2, y: H - 46))

// Text.
text("$ claude", mono(36, .regular), NSColor(white: 0.55, alpha: 1)).draw(at: NSPoint(x: 110, y: 380))
text("Claude Touchbar", mono(96, .bold), .white, kern: -2).draw(at: NSPoint(x: 104, y: 240))
text("// alive on your MacBook's Touch Bar", mono(36, .regular), coral).draw(at: NSPoint(x: 110, y: 170))
let features = text("> status · permissions · model · usage", mono(30, .regular), NSColor(white: 0.62, alpha: 1))
features.draw(at: NSPoint(x: 110, y: 100))
coral.setFill()
NSRect(x: 110 + features.size().width + 10, y: 100, width: 18, height: 38).fill()

// Pixel Claude with a glow.
let center = NSPoint(x: 1470, y: 260)
NSGradient(colors: [coral.withAlphaComponent(0.30), coral.withAlphaComponent(0)])!
    .draw(fromCenter: NSPoint(x: 1470, y: 250), radius: 0, toCenter: NSPoint(x: 1470, y: 250), radius: 330, options: [])
let pw: CGFloat = 17, ph = pw * 2
let x0 = center.x - pw * CGFloat(critter[0].count) / 2, yTop = center.y + ph * CGFloat(critter.count) / 2
coral.setFill()
for (r, row) in critter.enumerated() {
    for (c, ch) in row.enumerated() where ch == "#" {
        NSRect(x: x0 + CGFloat(c) * pw, y: yTop - CGFloat(r + 1) * ph, width: pw + 0.5, height: ph + 0.5).fill()
    }
}

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
