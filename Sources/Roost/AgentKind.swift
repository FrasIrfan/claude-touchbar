import AppKit

/// Which coding agent the Touch Bar is showing.
/// Claude Code sessions are always `.claude`. T3 Code's focused thread picks
/// the provider. The Cursor app itself shows `.cursor`, and so does its agent
/// chat, except with a Grok model, which shows `.grok`.
enum AgentKind: Codable, Hashable {
    case claude
    case grok
    case codex
    case cursor
    case opencode
    case other(String)

    static let t3BundleID = "com.t3tools.t3code"
    static let terminalBundleID = "com.apple.Terminal"
    /// Cursor is where Grok Build runs on this Mac.
    static let cursorBundleID = "com.todesktop.230313mzl4w4u92"

    var displayName: String {
        switch self {
        case .claude: return "Claude"
        case .grok: return "Grok"
        case .codex: return "Codex"
        case .cursor: return "Cursor"
        case .opencode: return "OpenCode"
        case .other(let name): return name
        }
    }

    /// File T3 writes under ~/.t3/caches after it polls that agent's usage.
    var cacheFileName: String? {
        switch self {
        case .claude: return "claudeAgent.json"
        case .grok: return "grok.json"
        case .codex: return "codex.json"
        case .cursor: return "cursor.json"
        case .opencode: return "opencode.json"
        case .other: return nil
        }
    }

    var color: NSColor {
        switch self {
        case .claude: return NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1)
        case .grok: return NSColor(srgbRed: 0.93, green: 0.94, blue: 0.96, alpha: 1)
        case .codex: return NSColor(srgbRed: 0.42, green: 0.78, blue: 0.55, alpha: 1)
        case .cursor: return NSColor(srgbRed: 0.55, green: 0.70, blue: 0.98, alpha: 1)
        case .opencode: return NSColor(srgbRed: 0.95, green: 0.72, blue: 0.32, alpha: 1)
        case .other: return NSColor(srgbRed: 0.75, green: 0.75, blue: 0.78, alpha: 1)
        }
    }

    /// Text color on a fill of `color`: dark on light accents (Grok's white).
    var textOnColor: NSColor {
        let c = color.usingColorSpace(.sRGB) ?? color
        let luminance = 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
        return luminance > 0.6 ? .black : .white
    }

    /// Idle mark. Claude keeps its pixel critter; the others use a letter.
    var monogram: String? {
        switch self {
        case .claude: return nil
        case .grok: return "G"
        case .codex: return "X"
        case .cursor: return "▸"
        case .opencode: return "O"
        case .other(let name):
            let letter = name.trimmingCharacters(in: .whitespaces).prefix(1)
            return letter.isEmpty ? "?" : String(letter).uppercased()
        }
    }

    static func fromProvider(_ raw: String) -> AgentKind {
        let id = raw.lowercased()
        if id.contains("claude") { return .claude }
        if id.contains("grok") { return .grok }
        if id.contains("codex") { return .codex }
        if id.contains("cursor") { return .cursor }
        if id.contains("opencode") { return .opencode }
        return .other(raw)
    }
}
