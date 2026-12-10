import AppKit

/// How much of the plan's usage limits is used: the 5-hour session window and
/// the weekly one. Claude Code puts this in its status line input
/// (`rate_limits`) for Pro, Max and Ultra plans; our status line script
/// forwards it here. See https://code.claude.com/docs/en/statusline
struct PlanUsage: Codable, Equatable {
    struct Window: Codable, Equatable {
        var percent: Double
        var resetsAt: Date?

        /// Once the reset time has passed, the window starts over at 0%.
        var currentPercent: Double {
            if let reset = resetsAt, reset <= Date() { return 0 }
            return min(max(percent, 0), 100)
        }
    }

    var fiveHour: Window?
    var sevenDay: Window?

    init(fiveHour: Window?, sevenDay: Window?) {
        self.fiveHour = fiveHour
        self.sevenDay = sevenDay
    }

    /// Reads `status.rate_limits` from a forwarded status line payload:
    /// `{"hook_event_name":"ClaudeTouchbarStatusLine","status":{…status line JSON…}}`.
    /// Nil when there's no usage in it (API-key billing, or before Claude's
    /// first reply in a session).
    init?(statusLinePayload data: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let status = root["status"] as? [String: Any],
              let limits = status["rate_limits"] as? [String: Any] else { return nil }
        func window(_ key: String) -> Window? {
            guard let w = limits[key] as? [String: Any],
                  let percent = (w["used_percentage"] as? NSNumber)?.doubleValue else { return nil }
            let reset = (w["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
            return Window(percent: percent, resetsAt: reset)
        }
        fiveHour = window("five_hour")
        sevenDay = window("seven_day")
        if fiveHour == nil && sevenDay == nil { return nil }
    }

    /// T3's cache uses `usedPercent` and an ISO `resetsAt`, and only includes
    /// windows the provider actually sent. `seven_day_fable` is a model slice,
    /// not the weekly plan window, so it is ignored here.
    init?(t3Windows windows: [[String: Any]]) {
        func window(_ id: String) -> Window? {
            guard let entry = windows.first(where: { $0["id"] as? String == id }),
                  let percent = (entry["usedPercent"] as? NSNumber)?.doubleValue else { return nil }
            let reset = (entry["resetsAt"] as? String).flatMap(Self.parseISO)
            return Window(percent: percent, resetsAt: reset)
        }
        fiveHour = window("five_hour")
        sevenDay = window("seven_day")
        if fiveHour == nil && sevenDay == nil { return nil }
    }

    private static func parseISO(_ text: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: text) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: text)
    }

    /// Claude Code leaves out a window once it has reset, so keep the last one
    /// we saw (it reads as 0% after its reset time).
    func merged(into old: PlanUsage?) -> PlanUsage {
        PlanUsage(fiveHour: fiveHour ?? old?.fiveHour, sevenDay: sevenDay ?? old?.sevenDay)
    }

    // MARK: - Saved between launches (usage is per account, not per session)

    private static var fileURL: URL { Config.directory.appendingPathComponent("usage.json") }

    static func load() -> PlanUsage? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(PlanUsage.self, from: data)
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { try? data.write(to: Self.fileURL, options: .atomic) }
    }

    // MARK: - Text

    /// "resets in 2h 10m", or "resets Fri 9 AM" when it's more than a day away.
    static func resetText(_ date: Date?) -> String {
        guard let date = date else { return "" }
        let left = date.timeIntervalSinceNow
        if left <= 0 { return "reset" }
        if left < 24 * 3600 {
            let minutes = Int(left / 60)
            return minutes < 60 ? "resets in \(max(minutes, 1))m" : "resets in \(minutes / 60)h \(minutes % 60)m"
        }
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEE j")
        return "resets " + f.string(from: date)
    }
}

enum UsageColors {
    static let coral = NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1)
    static let high = NSColor(srgbRed: 0.93, green: 0.30, blue: 0.26, alpha: 1)
    static let track = NSColor(white: 1, alpha: 0.18)

    /// The agent's color, turning red from 80%.
    static func fill(_ percent: Double, accent: NSColor = coral) -> NSColor { percent >= 80 ? high : accent }
}

/// The usage button's icon: two rings, like a tiny activity gauge.
/// Outer ring = 5-hour window, inner ring = week.
enum UsageRing {
    /// The last ring drawn: the same numbers give back the same image, so a
    /// once-a-second refresh draws nothing.
    private static var cache: (key: String, image: NSImage)?

    static func image(_ usage: PlanUsage?, accent: NSColor = UsageColors.coral) -> NSImage {
        let key = "\(usage?.fiveHour?.currentPercent ?? -1)|\(usage?.sevenDay?.currentPercent ?? -1)|\(accent)"
        if let cache, cache.key == key { return cache.image }
        let image = draw(usage, accent: accent)
        cache = (key, image)
        return image
    }

    private static func draw(_ usage: PlanUsage?, accent: NSColor) -> NSImage {
        let size = NSSize(width: 24, height: 24)
        let image = NSImage(size: size, flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            // One window only (Grok, or T3's weekly): draw it as the outer ring.
            if usage?.fiveHour == nil, let week = usage?.sevenDay {
                ring(center: center, radius: 9, width: 4, percent: week.currentPercent, accent: accent)
            } else {
                ring(center: center, radius: 10, width: 3.2, percent: usage?.fiveHour?.currentPercent, accent: accent)
                ring(center: center, radius: 5, width: 3.2, percent: usage?.sevenDay?.currentPercent, accent: accent)
            }
            return true
        }
        image.isTemplate = false
        return image
    }

    private static func ring(center: NSPoint, radius: CGFloat, width: CGFloat, percent: Double?, accent: NSColor) {
        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
        track.lineWidth = width
        UsageColors.track.setStroke()
        track.stroke()
        guard let p = percent, p > 0 else { return }
        // Clockwise from 12 o'clock, at least a dot so 1% is visible.
        let sweep = max(CGFloat(p) / 100 * 360, 8)
        let arc = NSBezierPath()
        arc.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - sweep, clockwise: true)
        arc.lineWidth = width
        arc.lineCapStyle = .round
        UsageColors.fill(p, accent: accent).setStroke()
        arc.stroke()
    }
}

/// One line of the usage view: `5-hour  ▓▓▓░░░  23%  · resets in 2h 10m`.
final class UsageMeterView: NSView {
    var title = "" { didSet { changed() } }
    var usageWindow: PlanUsage.Window? { didSet { changed() } }
    var accent: NSColor = UsageColors.coral { didSet { changed() } }

    private let barWidth: CGFloat = 110
    private let gap: CGFloat = 10
    private var titleFont: NSFont { .systemFont(ofSize: 14, weight: .medium) }
    private var percentFont: NSFont { .monospacedDigitSystemFont(ofSize: 15, weight: .semibold) }
    private var detailFont: NSFont { .monospacedDigitSystemFont(ofSize: 14, weight: .regular) }

    private var percentText: String {
        guard let w = usageWindow else { return "–" }
        return "\(Int(w.currentPercent.rounded()))%"
    }
    private var detailText: String {
        guard let w = usageWindow else { return "no data yet" }
        let reset = PlanUsage.resetText(w.resetsAt)
        return reset.isEmpty ? "" : "· " + reset
    }

    private func width(_ text: String, _ font: NSFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    override var intrinsicContentSize: NSSize {
        let w = width(title, titleFont) + gap + barWidth + gap + width(percentText, percentFont) + 6
            + width(detailText, detailFont)
        return NSSize(width: w, height: 30)
    }

    private func changed() {
        invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        var x: CGFloat = 0
        func text(_ s: String, _ font: NSFont, _ color: NSColor) {
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
            let size = (s as NSString).size(withAttributes: attrs)
            (s as NSString).draw(at: NSPoint(x: x, y: (bounds.height - size.height) / 2), withAttributes: attrs)
            x += ceil(size.width)
        }
        text(title, titleFont, NSColor(white: 0.75, alpha: 1))
        x += gap

        let bar = NSRect(x: x, y: (bounds.height - 8) / 2, width: barWidth, height: 8)
        UsageColors.track.setFill()
        NSBezierPath(roundedRect: bar, xRadius: 4, yRadius: 4).fill()
        if let p = usageWindow?.currentPercent, p > 0 {
            var fill = bar
            fill.size.width = max(8, barWidth * CGFloat(p) / 100)
            UsageColors.fill(p, accent: accent).setFill()
            NSBezierPath(roundedRect: fill, xRadius: 4, yRadius: 4).fill()
        }
        x += barWidth + gap

        text(percentText, percentFont, .white)
        x += 6
        text(detailText, detailFont, NSColor(white: 0.6, alpha: 1))
    }
}
