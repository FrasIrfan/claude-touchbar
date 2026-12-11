import Foundation

/// Connects the app to Claude Code (and disconnects it again):
///  - copies the hook relay script to ~/.claude-touchbar/
///  - adds it as a hook in ~/.claude/settings.json (backed up first; other
///    hooks are left alone)
///  - sets its status line script as Claude Code's status line, which is
///    how the plan usage (5-hour / weekly %) reaches the app. A status line
///    you already had keeps running through it, and comes back on uninstall
///  - adds a login item so the app starts with the Mac
///
/// Run by the .pkg installer as `ClaudeTouchbar --install-hooks`, and by the
/// menu's Uninstall item. Uses $HOME, so it acts on whoever runs it.
enum HookInstaller {
    /// PermissionRequest fires the moment Claude Code is about to ask for
    /// permission; Notification only after the prompt has waited ~6 seconds,
    /// so it's kept just as a fallback. Our hook never answers, it only
    /// listens: the usual prompt still appears.
    static let events = ["SessionStart", "SessionEnd", "Notification", "Stop",
                         "UserPromptSubmit", "PreToolUse", "PostToolUse", "PermissionRequest",
                         "SubagentStart", "SubagentStop", "PreCompact"]
    /// Grok runs the hooks above too (it reads ~/.claude/settings.json). These
    /// are Grok's own, so they go in Grok's hook folder, not Claude's settings.
    static let grokOnlyEvents = ["StopFailure", "StopCancelled", "PostCompact"]
    static var grokHooksURL: URL { home.appendingPathComponent(".grok/hooks/claude-touchbar.json") }
    static let relayName = "claude-touchbar-relay.sh"
    static let statusLineName = "claude-touchbar-statusline.sh"
    static let launchAgentLabel = "com.frasirfan.claudetouchbar"

    static var home: URL {
        URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory(),
            isDirectory: true)
    }
    static var appDir: URL { home.appendingPathComponent(".claude-touchbar", isDirectory: true) }
    static var relayURL: URL { appDir.appendingPathComponent(relayName) }
    static var statusLineURL: URL { appDir.appendingPathComponent(statusLineName) }
    /// The status line the user had before, kept to run alongside ours and to
    /// put back on uninstall: the whole setting, and just its command.
    static var previousStatusLineURL: URL { appDir.appendingPathComponent("previous-statusline.json") }
    static var previousStatusLineCommandURL: URL { appDir.appendingPathComponent("previous-statusline-command") }
    static var settingsURL: URL { home.appendingPathComponent(".claude/settings.json") }
    static var backupURL: URL { home.appendingPathComponent(".claude/settings.json.before-claude-touchbar") }
    static var launchAgentURL: URL {
        home.appendingPathComponent("Library/LaunchAgents/\(launchAgentLabel).plist")
    }

    struct InstallError: Error, CustomStringConvertible { let description: String }

    // MARK: - Install

    static func install(appPath: String) throws {
        let fm = FileManager.default

        // 1. Scripts, shipped inside the app bundle.
        try fm.createDirectory(at: appDir, withIntermediateDirectories: true)
        for script in [relayURL, statusLineURL] {
            let name = script.deletingPathExtension().lastPathComponent
            guard let bundled = Bundle.main.url(forResource: name, withExtension: "sh") else {
                throw InstallError(description: "\(script.lastPathComponent) missing from the app bundle")
            }
            if fm.fileExists(atPath: script.path) { try fm.removeItem(at: script) }
            try fm.copyItem(at: bundled, to: script)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        }

        // 2. Hooks in Claude Code's settings.
        var settings = try readSettings()
        if fm.fileExists(atPath: settingsURL.path) {
            if fm.fileExists(atPath: backupURL.path) { try fm.removeItem(at: backupURL) }
            try fm.copyItem(at: settingsURL, to: backupURL)
        }
        var hooks = settings["hooks"] as? [String: Any] ?? [:]
        for event in events {
            var groups = hooks[event] as? [[String: Any]] ?? []
            let present = groups.contains { group in
                (group["hooks"] as? [[String: Any]] ?? []).contains { isOurs($0) }
            }
            if !present {
                groups.append(["hooks": [["type": "command", "command": relayURL.path]]])
            }
            hooks[event] = groups
        }
        settings["hooks"] = hooks

        // 3. Status line (carries plan usage). Keep the user's own one.
        let current = settings["statusLine"] as? [String: Any]
        if !isOurStatusLine(current) {
            if let current = current {
                let saved = try JSONSerialization.data(withJSONObject: current, options: [.prettyPrinted, .sortedKeys])
                try saved.write(to: previousStatusLineURL, options: .atomic)
                try ((current["command"] as? String) ?? "").write(to: previousStatusLineCommandURL,
                                                                    atomically: true, encoding: .utf8)
            }
            var ours = current ?? [:]
            ours["type"] = "command"
            ours["command"] = statusLineURL.path
            settings["statusLine"] = ours
        }
        try writeSettings(settings)

        // 4. Grok's own events, when Grok is installed.
        if fm.fileExists(atPath: home.appendingPathComponent(".grok").path) {
            try fm.createDirectory(at: grokHooksURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            var grokHooks: [String: Any] = [:]
            for event in grokOnlyEvents {
                grokHooks[event] = [["hooks": [["type": "command", "command": relayURL.path]]]]
            }
            let data = try JSONSerialization.data(withJSONObject: ["hooks": grokHooks],
                                                  options: [.prettyPrinted, .sortedKeys])
            try data.write(to: grokHooksURL, options: .atomic)
        }

        // 5. Start at login.
        try fm.createDirectory(at: launchAgentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let agent: [String: Any] = [
            "Label": launchAgentLabel,
            "ProgramArguments": ["/usr/bin/open", "-a", appPath],
            "RunAtLoad": true,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: agent, format: .xml, options: 0)
        try data.write(to: launchAgentURL, options: .atomic)
    }

    // MARK: - Uninstall

    static func uninstall() throws {
        let fm = FileManager.default
        try? fm.removeItem(at: grokHooksURL)
        if fm.fileExists(atPath: settingsURL.path) {
            var settings = try readSettings()
            if var hooks = settings["hooks"] as? [String: Any] {
                for (event, value) in hooks {
                    guard let groups = value as? [[String: Any]] else { continue }
                    let kept: [[String: Any]] = groups.compactMap { group in
                        var g = group
                        let inner = (group["hooks"] as? [[String: Any]] ?? []).filter { !isOurs($0) }
                        if inner.isEmpty { return nil }
                        g["hooks"] = inner
                        return g
                    }
                    if kept.isEmpty { hooks.removeValue(forKey: event) } else { hooks[event] = kept }
                }
                if hooks.isEmpty { settings.removeValue(forKey: "hooks") } else { settings["hooks"] = hooks }
            }
            if isOurStatusLine(settings["statusLine"] as? [String: Any]) {
                // Put back the status line the user had, or none.
                if let data = try? Data(contentsOf: previousStatusLineURL),
                   let previous = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    settings["statusLine"] = previous
                } else {
                    settings.removeValue(forKey: "statusLine")
                }
            }
            try writeSettings(settings)
        }
        try? fm.removeItem(at: launchAgentURL)
        try? fm.removeItem(at: appDir)
    }

    static var isInstalled: Bool {
        guard let settings = try? readSettings(), let hooks = settings["hooks"] as? [String: Any] else { return false }
        return hooks.values.contains { value in
            (value as? [[String: Any]] ?? []).contains { group in
                (group["hooks"] as? [[String: Any]] ?? []).contains { isOurs($0) }
            }
        }
    }

    // MARK: - Helpers

    private static func isOurStatusLine(_ statusLine: [String: Any]?) -> Bool {
        (statusLine?["command"] as? String)?.hasSuffix("/" + statusLineName) ?? false
    }

    private static func isOurs(_ hook: [String: Any]) -> Bool {
        (hook["command"] as? String)?.hasSuffix("/" + relayName) ?? false
    }

    private static func readSettings() throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: settingsURL.path) else { return [:] }
        let data = try Data(contentsOf: settingsURL)
        if data.isEmpty { return [:] }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            // Never overwrite a settings file we can't read.
            throw InstallError(description: "\(settingsURL.path) is not valid JSON; left unchanged")
        }
        return object
    }

    private static func writeSettings(_ settings: [String: Any]) throws {
        try FileManager.default.createDirectory(at: settingsURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        var data = try JSONSerialization.data(withJSONObject: settings,
                                              options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        data.append(0x0A)
        try data.write(to: settingsURL, options: .atomic)
    }
}
