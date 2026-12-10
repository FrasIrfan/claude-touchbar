import AppKit

/// The little Claude starburst. Breathes and turns while Claude is thinking,
/// blinks when it needs permission, and sits still when it's done.
final class ClaudeGlyphView: NSView {
    enum State { case thinking, permission, done }

    var state: State = .done { didSet { needsDisplay = true } }
    var agent: AgentKind = .claude { didSet { needsDisplay = true } }

    private var phase: CGFloat = 0
    private var timer: Timer?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 12.0, repeats: true) { [weak self] _ in
            guard let self, self.state != .done else { return }
            self.phase += 0.08
            self.needsDisplay = true
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit { timer?.invalidate() }

    // Let taps fall through to the button this view sits in.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override var intrinsicContentSize: NSSize { NSSize(width: 30, height: 30) }

    override func draw(_ dirtyRect: NSRect) {
        var alpha: CGFloat = 1
        if state == .permission { alpha = 0.35 + 0.65 * abs(sin(phase * 2.5)) }

        // README: still when idle, spinning while working, blinking when it
        // needs you. Claude's working mark is the starburst. Cursor's idle
        // mark is the 2D cube from cursor.com/brand.
        if agent == .cursor || agent == .grok {
            drawCursorCube(alpha)
            return
        }
        if agent != .claude {
            drawMonogram(alpha)
            if state == .thinking { drawSpinner() }
            return
        }
        if state == .done { drawIdleLogo(); return }
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let breathe: CGFloat = state == .thinking ? 0.9 + 0.1 * sin(phase) : 1
        let rayLength = min(bounds.width, bounds.height) * 0.42 * breathe
        let rotation: CGFloat = state == .thinking ? phase * 0.15 : 0

        let path = NSBezierPath()
        path.lineWidth = 2
        path.lineCapStyle = .round
        let rayCount = 9
        for i in 0..<rayCount {
            let angle = (CGFloat(i) / CGFloat(rayCount)) * 2 * .pi + rotation
            path.move(to: CGPoint(x: center.x + cos(angle) * rayLength * 0.35,
                                  y: center.y + sin(angle) * rayLength * 0.35))
            path.line(to: CGPoint(x: center.x + cos(angle) * rayLength,
                                  y: center.y + sin(angle) * rayLength))
        }
        agent.color.withAlphaComponent(alpha).setStroke()
        path.stroke()
    }

    private func drawMonogram(_ alpha: CGFloat) {
        let letter = agent.monogram ?? "?"
        let color = agent.color.withAlphaComponent(alpha)
        let d = min(bounds.width, bounds.height) * 0.72
        let rect = NSRect(x: bounds.midX - d / 2, y: bounds.midY - d / 2, width: d, height: d)
        let circle = NSBezierPath(ovalIn: rect)
        color.withAlphaComponent(alpha * 0.18).setFill()
        circle.fill()
        color.setStroke()
        circle.lineWidth = 1.6
        circle.stroke()
        let font = NSFont.systemFont(ofSize: d * 0.46, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let size = (letter as NSString).size(withAttributes: attrs)
        (letter as NSString).draw(at: NSPoint(x: bounds.midX - size.width / 2,
                                              y: bounds.midY - size.height / 2),
                                  withAttributes: attrs)
    }

    private func drawSpinner() {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let radius = min(bounds.width, bounds.height) / 2 - 1.2
        let start = (phase * 40).truncatingRemainder(dividingBy: 360)
        let arc = NSBezierPath()
        arc.appendArc(withCenter: center, radius: radius, startAngle: start, endAngle: start + 85, clockwise: false)
        arc.lineWidth = 2
        arc.lineCapStyle = .round
        agent.color.setStroke()
        arc.stroke()
    }

    /// Idle: the little pixel Claude critter from Claude Code's welcome
    /// screen, traced from its block characters (" ▐▛███▜▌ / ▝▜█████▛▘ / ▘▘ ▝▝").
    private static let critter = [
        "..############..",
        "..##.######.##..",
        "################",
        "..############..",
        "...#.#....#.#...",
    ]

    private func drawIdleLogo() {
        let rows = Self.critter
        let cols = rows[0].count
        // Terminal quadrant pixels are about twice as tall as they are wide.
        let pw = min(bounds.width / CGFloat(cols), bounds.height / CGFloat(rows.count) / 2)
        let ph = pw * 2
        let originX = bounds.midX - pw * CGFloat(cols) / 2
        let originY = bounds.midY + ph * CGFloat(rows.count) / 2
        let path = NSBezierPath()
        for (r, row) in rows.enumerated() {
            for (c, ch) in row.enumerated() where ch == "#" {
                path.appendRect(NSRect(x: originX + CGFloat(c) * pw,
                                       y: originY - CGFloat(r + 1) * ph,
                                       width: pw, height: ph))
            }
        }
        agent.color.setFill()
        path.fill()
    }

    /// `CUBE_2D_DARK.svg` from the brand kit linked on https://cursor.com/brand.
    /// The guidelines say 2D is the default and 2.5D is for larger applications,
    /// so the 30pt Control Strip uses this path. Fill is the file's `#edecec`.
    /// The kit ships still artwork only; there is no animation file in it.
    private static let cursorCubePathData =
        "M457.43,125.94L244.42,2.96c-6.84-3.95-15.28-3.95-22.12,0L9.3,125.94c-5.75,3.32-9.3,9.46-9.3,16.11v247.99c0,6.65,3.55,12.79,9.3,16.11l213.01,122.98c6.84,3.95,15.28,3.95,22.12,0l213.01-122.98c5.75-3.32,9.3-9.46,9.3-16.11v-247.99c0-6.65-3.55-12.79-9.3-16.11h-.01ZM444.05,151.99l-205.63,356.16c-1.39,2.4-5.06,1.42-5.06-1.36v-233.21c0-4.66-2.49-8.97-6.53-11.31L24.87,145.67c-2.4-1.39-1.42-5.06,1.36-5.06h411.26c5.84,0,9.49,6.33,6.57,11.39h-.01Z"
    private static let cursorViewBox = CGSize(width: 466.73, height: 532.09)
    /// `#edecec` from CUBE_2D_DARK.svg.
    private static let cursorCubeFill = NSColor(srgbRed: 237.0 / 255, green: 236.0 / 255, blue: 236.0 / 255, alpha: 1)

    private func drawCursorCube(_ alpha: CGFloat) {
        let path = cursorMarkPath()
        if state == .thinking {
            let breathe: CGFloat = 0.9 + 0.1 * sin(phase)
            // Same turn rate as Claude's starburst (`phase * 0.15`).
            // NSAffineTransform applies the last call first, so the
            // translate-to-center call is written last.
            let turn = NSAffineTransform()
            turn.translateX(by: bounds.midX, yBy: bounds.midY)
            turn.rotate(byRadians: phase * 0.15)
            turn.scale(by: breathe)
            turn.translateX(by: -bounds.midX, yBy: -bounds.midY)
            path.transform(using: turn as AffineTransform)
        }
        Self.cursorCubeFill.withAlphaComponent(alpha).setFill()
        path.fill()
    }

    /// The commands this file actually uses: M L l h v c Z.
    private func cursorMarkPath() -> NSBezierPath {
        let d = Self.cursorCubePathData
        var i = d.startIndex
        func skip() {
            while i < d.endIndex, d[i] == " " || d[i] == "," { i = d.index(after: i) }
        }
        func readNum() -> CGFloat? {
            skip()
            guard i < d.endIndex else { return nil }
            let start = i
            if d[i] == "-" || d[i] == "+" { i = d.index(after: i) }
            var sawDigit = false
            while i < d.endIndex, d[i].isNumber || d[i] == "." {
                sawDigit = true
                i = d.index(after: i)
            }
            guard sawDigit, let value = Double(d[start..<i]) else {
                i = start
                return nil
            }
            return CGFloat(value)
        }

        let path = NSBezierPath()
        var cmd: Character = "M"
        var cx: CGFloat = 0
        var cy: CGFloat = 0
        let vb = Self.cursorViewBox
        let scale = min(bounds.width, bounds.height) * 0.92 / max(vb.width, vb.height)
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: bounds.midX + (x - vb.width / 2) * scale,
                    y: bounds.midY - (y - vb.height / 2) * scale)
        }

        while i < d.endIndex {
            skip()
            if i >= d.endIndex { break }
            let ch = d[i]
            if ch.isLetter {
                cmd = ch
                i = d.index(after: i)
            }
            switch cmd {
            case "M":
                guard let x = readNum(), let y = readNum() else { return path }
                cx = x
                cy = y
                path.move(to: pt(cx, cy))
                cmd = "L"
            case "L":
                guard let x = readNum(), let y = readNum() else { return path }
                cx = x
                cy = y
                path.line(to: pt(cx, cy))
            case "l":
                guard let dx = readNum(), let dy = readNum() else { return path }
                cx += dx
                cy += dy
                path.line(to: pt(cx, cy))
            case "h":
                guard let dx = readNum() else { return path }
                cx += dx
                path.line(to: pt(cx, cy))
            case "v":
                guard let dy = readNum() else { return path }
                cy += dy
                path.line(to: pt(cx, cy))
            case "c":
                guard let dx1 = readNum(), let dy1 = readNum(),
                      let dx2 = readNum(), let dy2 = readNum(),
                      let dx = readNum(), let dy = readNum() else { return path }
                let c1 = pt(cx + dx1, cy + dy1)
                let c2 = pt(cx + dx2, cy + dy2)
                cx += dx
                cy += dy
                path.curve(to: pt(cx, cy), controlPoint1: c1, controlPoint2: c2)
            case "Z", "z":
                path.close()
            default:
                return path
            }
        }
        return path
    }
}
