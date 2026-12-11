// Draws the README banner (docs/images/banner.png): a terminal window with the Roost name and logo.
// Run from the repo folder: swift scripts/make-banner.swift docs/images/banner.png
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/images/banner.png"
let W: CGFloat = 1800, H: CGFloat = 560
// The bird's rose, from the logo (packaging/AppIcon.png, drawn by scripts/make-icon.swift).
let rose = NSColor(srgbRed: 0xF2/255, green: 0x6B/255, blue: 0x73/255, alpha: 1)
let logo = NSImage(contentsOfFile: "packaging/AppIcon.png")!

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
text("$ claude", mono(36, .regular), NSColor(white: 0.55, alpha: 1)).draw(at: NSPoint(x: 110, y: 400))
text("Roost", mono(140, .bold), .white, kern: -4).draw(at: NSPoint(x: 100, y: 222))
text("// your coding agents, roosting on the Touch Bar", mono(34, .regular), rose).draw(at: NSPoint(x: 110, y: 170))
let features = text("> status · permissions · model · usage", mono(30, .regular), NSColor(white: 0.62, alpha: 1))
features.draw(at: NSPoint(x: 110, y: 100))
rose.setFill()
NSRect(x: 110 + features.size().width + 10, y: 100, width: 18, height: 38).fill()

// The logo with a glow.
let center = NSPoint(x: 1460, y: 248)
NSGradient(colors: [rose.withAlphaComponent(0.28), rose.withAlphaComponent(0)])!
    .draw(fromCenter: center, radius: 0, toCenter: center, radius: 330, options: [])
let side: CGFloat = 460
logo.draw(in: NSRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side))

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
