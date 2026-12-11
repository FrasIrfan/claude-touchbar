import Foundation

/// Connects the app to Claude Code (and disconnects it again):
///  - copies the hook relay script to ~/.roost/
///  - adds it as a hook in ~/.claude/settings.json (backed up first; other
///    hooks are left alone)
///  - sets its status line script as Claude Code's status line, which is
///    how the plan usage (5-hour / weekly %) reaches the app. A status line
///    you already had keeps running through it, and comes back on uninstall
///  - adds a login item so the app starts with the Mac
///
/// Run by the .pkg installer as `Roost --install-hooks`, and by the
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
    static var grokHooksURL: URL { home.appendingPathComponent(".grok/hooks/roost.json") }
    static let relayName = "roost-relay.sh"
    static let statusLineName = "roost-statusline.sh"
    static let launchAgentLabel = "com.frasirfan.roost"

    static var home: URL {
        URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory(),
            isDirectory: true)
    }
    static var appDir: URL { home.appendingPathComponent(".roost", isDirectory: true) }
    static var relayURL: URL { appDir.appendingPathComponent(relayName) }
    static var statusLineURL: URL { appDir.appendingPathComponent(statusLineName) }
    /// The status line the user had before, kept to run alongside ours and to
    /// put back on uninstall: the whole setting, and just its command.
    static var previousStatusLineURL: URL { appDir.appendingPathComponent("previous-statusline.json") }
    static var previousStatusLineCommandURL: URL { appDir.appendingPathComponent("previous-statusline-command") }
    static var settingsURL: URL { home.appendingPathComponent(".claude/settings.json") }
    static var backupURL: URL { home.appendingPathComponent(".claude/settings.json.before-roost") }
    static var launchAgentURL: URL {
        home.appendingPathComponent("Library/LaunchAgents/\(launchAgentLabel).plist")
    }

    /// Roost was called Claude Touchbar up to 0.1. What it left: install()
    /// carries over what's worth keeping and removes the rest.
    enum Legacy {
        static let relayName = "claude-touchbar-relay.sh"
        static let statusLineName = "claude-touchbar-statusline.sh"
        static var appDir: URL { home.appendingPathComponent(".claude-touchbar", isDirectory: true) }
        static var grokHooksURL: URL { home.appendingPathComponent(".grok/hooks/claude-touchbar.json") }
        static var launchAgentURL: URL { home.appendingPathComponent("Library/LaunchAgents/com.frasirfan.claudetouchbar.plist") }
        static var backupURL: URL { home.appendingPathComponent(".claude/settings.json.before-claude-touchbar") }
        /// Sessions, plan usage, your config, the status line you had before,
        /// and the log.
        static let keptFiles = ["sessions.json", "usage.json", "config.json",
                                "previous-statusline.json", "previous-statusline-command", "activity.log"]
    }

    struct InstallError: Error, CustomStringConvertible { let description: String }

    // MARK: - Install

    static func install(appPath: String) throws {
        let fm = FileManager.default

        // 1. Scripts, shipped inside the app bundle. Plus what Claude Touchbar
        //    kept, the first time.
        try fm.createDirectory(at: appDir, withIntermediateDirectories: true)
        for name in Legacy.keptFiles {
            let from = Legacy.appDir.appendingPathComponent(name), to = appDir.appendingPathComponent(name)
            if fm.fileExists(atPath: from.path), !fm.fileExists(atPath: to.path) { try? fm.copyItem(at: from, to: to) }
        }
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
        // Ours are replaced, so hooks from Claude Touchbar's days point here now.
        var hooks = removingOurHooks(from: settings["hooks"] as? [String: Any] ?? [:])
        for event in events {
            var groups = hooks[event] as? [[String: Any]] ?? []
            groups.append(["hooks": [["type": "command", "command": relayURL.path]]])
            hooks[event] = groups
        }
        settings["hooks"] = hooks

        // 3. Status line (carries plan usage). Keep the user's own one.
        let current = settings["statusLine"] as? [String: Any]
        if var ours = current, isOurStatusLine(ours) {
            ours["command"] = statusLineURL.path   // ours already, maybe under the old name
            settings["statusLine"] = ours
        } else {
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

        // 6. Claude Touchbar's leftovers, now that nothing points at them.
        removeLegacy()
    }

    private static func removeLegacy() {
        let fm = FileManager.default
        for url in [Legacy.appDir, Legacy.grokHooksURL, Legacy.launchAgentURL, Legacy.backupURL] {
            try? fm.removeItem(at: url)
        }
    }

    // MARK: - Uninstall

    static func uninstall() throws {
        let fm = FileManager.default
        try? fm.removeItem(at: grokHooksURL)
        if fm.fileExists(atPath: settingsURL.path) {
            var settings = try readSettings()
            if let hooks = settings["hooks"] as? [String: Any] {
                let kept = removingOurHooks(from: hooks)
                if kept.isEmpty { settings.removeValue(forKey: "hooks") } else { settings["hooks"] = kept }
            }
            if isOurStatusLine(settings["statusLine"] as? [String: Any]) {
                // Put back the status line the user had, or none.
                let saved = [previousStatusLineURL, Legacy.appDir.appendingPathComponent("previous-statusline.json")]
                if let data = saved.lazy.compactMap({ try? Data(contentsOf: $0) }).first,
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
        removeLegacy()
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

    /// Ours: Roost's script, or Claude Touchbar's from before the rename.
    private static func isOurStatusLine(_ statusLine: [String: Any]?) -> Bool {
        guard let command = statusLine?["command"] as? String else { return false }
        return command.hasSuffix("/" + statusLineName) || command.hasSuffix("/" + Legacy.statusLineName)
    }

    private static func isOurs(_ hook: [String: Any]) -> Bool {
        guard let command = hook["command"] as? String else { return false }
        return command.hasSuffix("/" + relayName) || command.hasSuffix("/" + Legacy.relayName)
    }

    /// The hooks without ours; groups and events left empty are dropped.
    private static func removingOurHooks(from hooks: [String: Any]) -> [String: Any] {
        var hooks = hooks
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
        return hooks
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
