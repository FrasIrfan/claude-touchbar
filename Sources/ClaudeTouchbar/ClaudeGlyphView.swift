import AppKit

/// The little Claude starburst. Breathes and turns while Claude is thinking,
/// blinks when it needs permission, and sits still when it's done.
final class ClaudeGlyphView: NSView {
    enum State { case thinking, permission, done }

    var state: State = .done { didSet { needsDisplay = true } }

    private let coral = NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1)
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
        if state == .done { drawIdleLogo(); return }
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let breathe: CGFloat = state == .thinking ? 0.9 + 0.1 * sin(phase) : 1
        let rayLength = min(bounds.width, bounds.height) * 0.42 * breathe
        let rotation: CGFloat = state == .thinking ? phase * 0.15 : 0
        var alpha: CGFloat = 1
        if state == .permission { alpha = 0.35 + 0.65 * abs(sin(phase * 2.5)) }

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
        coral.withAlphaComponent(alpha).setStroke()
        path.stroke()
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
        coral.setFill()
        path.fill()
    }
}
