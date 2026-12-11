// Draws the app icon (1024×1024 PNG). Run: swift scripts/make-icon.swift out.png
// Roost's mark: a red bird sitting on a Touch Bar, in a dark macOS tile.
import AppKit

let size: CGFloat = 1024
func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}
let red = rgb(0xFF6363), redHi = rgb(0xFF8A85), redDeep = rgb(0xE2364B)

// Draw into an exact 1024×1024 bitmap (not screen-scaled), transparent background.
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: stops.map { $0.1 } as CFArray, locations: stops.map { $0.0 })!
}

// Everything below is drawn in SVG-style coordinates: origin top left, y down.
ctx.translateBy(x: 0, y: size)
ctx.scaleBy(x: 1, y: -1)

// A path from SVG path data: M, L, H, V, C and Z, absolute or relative.
func svgPath(_ d: String, scale k: CGFloat = 1, at o: CGPoint = .zero) -> CGPath {
    let path = CGMutablePath()
    let scanner = Scanner(string: d)
    scanner.charactersToBeSkipped = .whitespaces.union(CharacterSet(charactersIn: ","))
    var command: Character = "M", p = CGPoint.zero, start = CGPoint.zero
    func num() -> CGFloat { CGFloat(scanner.scanDouble()!) }
    func put(_ q: CGPoint) -> CGPoint { CGPoint(x: o.x + q.x * k, y: o.y + q.y * k) }
    while !scanner.isAtEnd {
        let mark = scanner.currentIndex
        if let c = scanner.scanCharacter(), "MLHVCZmlhvcz".contains(c) { command = c } else { scanner.currentIndex = mark }
        let rel = command.isLowercase
        func pt() -> CGPoint { let x = num(), y = num(); return rel ? CGPoint(x: p.x + x, y: p.y + y) : CGPoint(x: x, y: y) }
        switch command {
        case "M", "m": p = pt(); start = p; path.move(to: put(p)); command = rel ? "l" : "L"
        case "L", "l": p = pt(); path.addLine(to: put(p))
        case "H", "h": let x = num(); p.x = rel ? p.x + x : x; path.addLine(to: put(p))
        case "V", "v": let y = num(); p.y = rel ? p.y + y : y; path.addLine(to: put(p))
        case "C", "c":
            let c1 = pt(), c2 = pt(), e = pt()
            path.addCurve(to: put(e), control1: put(c1), control2: put(c2)); p = e
        default: path.closeSubpath(); p = start
        }
    }
    return path
}
func fill(_ path: CGPath, _ color: CGColor) { ctx.addPath(path); ctx.setFillColor(color); ctx.fillPath() }
func fill(_ path: CGPath, linear g: CGGradient, from y0: CGFloat, to y1: CGFloat) {
    ctx.saveGState(); ctx.addPath(path); ctx.clip()
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}
func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
    CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
}

// The tile: dark like a MacBook keyboard deck, with a red glow behind the bird.
let tile = rounded(100, 100, 824, 824, 185)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 12), blur: 28, color: rgb(0x000000, 0.45))
fill(tile, rgb(0x16161a))
ctx.restoreGState()
fill(tile, linear: gradient([(0, rgb(0x2a2a30)), (1, rgb(0x0b0b0d))]), from: 100, to: 924)
ctx.saveGState(); ctx.addPath(tile); ctx.clip()
ctx.drawRadialGradient(gradient([(0, red.copy(alpha: 0.40)!), (1, red.copy(alpha: 0)!)]),
                       startCenter: CGPoint(x: 512, y: 470), startRadius: 0, endCenter: CGPoint(x: 512, y: 470), endRadius: 420, options: [])
ctx.restoreGState()
fill(tile, linear: gradient([(0, rgb(0xFFFFFF, 0.14)), (0.45, rgb(0xFFFFFF, 0))]), from: 100, to: 924)
ctx.addPath(rounded(101.5, 101.5, 821, 821, 183.5)); ctx.setStrokeColor(rgb(0xFFFFFF, 0.10)); ctx.setLineWidth(3); ctx.strokePath()

// The mark, drawn in a 100 × 100 box (the same paths as the launch film's brand.jsx).
ctx.translateBy(x: 167, y: 138)
ctx.scaleBy(x: 6.9, y: 6.9)

// The bird faces right and sits on the bar (top edge y = 70); its tail drops behind the bar.
let body = svgPath("M64 24.5 C71.5 24.5 77 30 77 37.5 C77 44.5 75.5 48 74 51.5 C73 61 66.5 70.5 56 71.5 L36 71.5 C30 71.5 26.5 66.5 28 61 C29.5 54.5 38.5 48 50.5 46 C52 42 51.5 38.5 51.5 36.5 C51.5 30 57 24.5 64 24.5 Z")
let tail = svgPath("M34.5 62 L13 77 L16.5 81 L42 70 Z")
let beak = svgPath("M76.4 32.6 L88.5 38.2 L76.6 43.4 Z")
let wing = svgPath("M37 59.5 C45 50.5 60 51.5 67 60.5 C59 67.5 45.5 67.5 37 59.5 Z")
let feathers = gradient([(0, redHi), (1, redDeep)])
fill(tail, linear: feathers, from: 24, to: 72)
fill(body, linear: feathers, from: 24, to: 72)
fill(wing, rgb(0x5A0A14, 0.22))
fill(beak, rgb(0xFF9E99))
fill(CGPath(ellipseIn: CGRect(x: 67.5 - 3.3, y: 35 - 3.3, width: 6.6, height: 6.6), transform: nil), rgb(0x1A0B0E))

// The Touch Bar: black glass in a light rim and the bird's red reflection.
let bar = rounded(6, 70, 88, 13, 6.5)
fill(bar, linear: gradient([(0, rgb(0x1D1D21)), (0.5, rgb(0x060607)), (1, rgb(0x000000))]), from: 70, to: 83)
ctx.saveGState(); ctx.addPath(bar); ctx.clip()
ctx.translateBy(x: 52, y: 72.5); ctx.scaleBy(x: 21, y: 6)
ctx.drawRadialGradient(gradient([(0, red.copy(alpha: 0.55)!), (1, red.copy(alpha: 0)!)]),
                       startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
ctx.restoreGState()

// The keys: esc on the left, two buttons on the right.
fill(rounded(10.2, 73.4, 10.5, 6.2, 1.6), rgb(0xFFFFFF, 0.13))
fill(rounded(74, 73.4, 6, 6.2, 1.6), rgb(0xFFFFFF, 0.10))
fill(rounded(82, 73.4, 6, 6.2, 1.6), rgb(0xFFFFFF, 0.10))
ctx.saveGState()
ctx.addPath(rounded(6.35, 70.35, 87.3, 12.3, 6.15)); ctx.setLineWidth(0.7); ctx.replacePathWithStrokedPath(); ctx.clip()
ctx.drawLinearGradient(gradient([(0, rgb(0xFFFFFF, 0.55)), (1, rgb(0xFFFFFF, 0.14))]),
                       start: CGPoint(x: 0, y: 70), end: CGPoint(x: 0, y: 83), options: [])
ctx.restoreGState()
for x: CGFloat in [46.5, 55.5] { fill(rounded(x, 67.5, 2.6, 5.2, 1.3), rgb(0xB8243A)) }

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
