import Foundation

/// User-editable settings, loaded from ~/.claude-touchbar/config.json.
/// Everything has a sensible default so the file is optional.
struct Config: Decodable {
    /// Apps Claude Code may run in. Used to find where to type when the
    /// session hasn't reported its app yet.
    var terminalBundleIDs: [String] = [
        "com.apple.Terminal",
        "com.googlecode.iterm2",
        "dev.warp.Warp-Stable",
        "com.github.wez.wezterm",
        "net.kovidgoyal.kitty",
        "com.mitchellh.ghostty",
        "org.alacritty",
        "co.zeit.hyper",
        "com.todesktop.230313mzl4w4u92",  // Cursor (integrated terminal)
        "com.microsoft.VSCode",            // VS Code (integrated terminal)
    ]

    /// Models offered when you tap the model name (full ids work with /model).
    var models: [String] = ["claude-fable-5-2", "claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5"]

    /// Effort levels offered when you tap the effort (passed to /effort).
    var efforts: [String] = ["auto", "low", "medium", "high", "xhigh", "max"]



    static var directory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude-touchbar", isDirectory: true)
    }

    static var socketPath: String {
        directory.appendingPathComponent("claude-touchbar.sock").path
    }

    static func load() -> Config {
        let url = directory.appendingPathComponent("config.json")
        guard let data = try? Data(contentsOf: url),
              let config = try? JSONDecoder().decode(Config.self, from: data)
        else {
            return Config()
        }
        return config
    }

    // Let people omit keys they don't care about in config.json.
    private enum CodingKeys: String, CodingKey {
        case terminalBundleIDs, models, efforts
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Config()
        terminalBundleIDs = try c.decodeIfPresent([String].self, forKey: .terminalBundleIDs) ?? defaults.terminalBundleIDs
        models = try c.decodeIfPresent([String].self, forKey: .models) ?? defaults.models
        efforts = try c.decodeIfPresent([String].self, forKey: .efforts) ?? defaults.efforts
    }
}
