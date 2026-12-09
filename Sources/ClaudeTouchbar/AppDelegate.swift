import AppKit

/// Wires hook events to the Touch Bar:
///  - while any Claude Code session is alive, an animated ✳ sits in the
///    Control Strip; the rest of the Touch Bar stays exactly as macOS has it
///  - tapping it shows the status: Thinking… / Needs permission / Done ✓
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let sessionInfo = SessionInfo()
    private lazy var touchBarController = TouchBarController(sessionInfo: sessionInfo)
    private var socketServer: HookSocketServer?
    private var statusItem: NSStatusItem?
    private var activeSessions: Set<String> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        setUpMenuBarItem()
        KeySender.ensureTrusted()  // Allow/Reject buttons press keys in your terminal
        // Record whether we can type, so it's easy to check from the terminal.
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
            let state = KeySender.isTrusted ? "trusted\n" : "NOT trusted\n"
            try? state.write(to: Config.directory.appendingPathComponent("accessibility.txt"),
                             atomically: true, encoding: .utf8)
        }.fire()
        try? FileManager.default.createDirectory(at: Config.directory, withIntermediateDirectories: true)
        let server = HookSocketServer(path: Config.socketPath) { [weak self] data in
            DispatchQueue.main.async { self?.handleHookPayload(data) }
        }
        do {
            try server.start()
            socketServer = server
        } catch {
            NSLog("Claude Touchbar: could not open hook socket — \(error.localizedDescription)")
        }
    }

    private func handleHookPayload(_ data: Data) {
        guard let event = try? JSONDecoder().decode(HookEvent.self, from: data) else { return }

        // From our status line script: plan usage only, not a session event.
        if event.hookEventName == "ClaudeTouchbarStatusLine" {
            if let usage = PlanUsage(statusLinePayload: data) { touchBarController.updateUsage(usage) }
            return
        }

        // Any event from a session means it's alive (covers sessions that
        // started before Claude Touchbar was launched).
        if event.hookEventName != "SessionEnd", let id = event.sessionId {
            activeSessions.insert(id)
            if let host = event.touchbarHost { touchBarController.hostApp = host }
            // Follow the most recently active session's transcript for model + effort.
            if let transcript = event.transcriptPath {
                sessionInfo.watch(transcriptPath: transcript)
            }
        }

        switch event.hookEventName {
        case "SessionStart":
            touchBarController.setStatus(.ready)
        case "SessionEnd":
            if let id = event.sessionId { activeSessions.remove(id) }
        case "UserPromptSubmit", "PreToolUse", "PostToolUse":
            touchBarController.setStatus(.thinking)
        case "PermissionRequest", "Notification":
            if event.isPermissionRequest {
                if let tool = event.toolName { touchBarController.permissionTool = tool }
                touchBarController.setStatus(.permission)
            }
        case "Stop":
            touchBarController.setStatus(.done)
        case "ClaudeTouchbarDebug":
            // Local-only test hook: open a picker without tapping the bar.
            touchBarController.debugOpenPicker(event.message ?? "model")
            return
        default:
            break
        }

        if activeSessions.isEmpty {
            sessionInfo.stop()
            touchBarController.hideTrayIcon()
        } else {
            touchBarController.showTrayIcon()
        }
    }

    private func setUpMenuBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.title = "✳"
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Claude Touchbar is watching for Claude Code sessions", action: nil, keyEquivalent: ""))
        menu.addItem(.separator())
        let logItem = NSMenuItem(title: "Show Activity Log", action: #selector(showActivityLog), keyEquivalent: "l")
        logItem.target = self
        menu.addItem(logItem)
        menu.addItem(.separator())
        let uninstallItem = NSMenuItem(title: "Uninstall Claude Touchbar…", action: #selector(uninstall), keyEquivalent: "")
        uninstallItem.target = self
        menu.addItem(uninstallItem)
        menu.addItem(NSMenuItem(title: "Quit Claude Touchbar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }

    /// Opens a Terminal window that follows the activity log live.
    @objc private func showActivityLog() {
        let log = Config.directory.appendingPathComponent("activity.log").path
        if !FileManager.default.fileExists(atPath: log) { ActivityLog.write("log started") }
        let script = Config.directory.appendingPathComponent("show-log.command")
        let body = "#!/bin/zsh\nclear\necho 'Claude Touchbar activity (Ctrl+C to stop)'\ntail -n 30 -f '\(log)'\n"
        try? body.write(to: script, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        NSWorkspace.shared.open([script], withApplicationAt: URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"),
                                configuration: NSWorkspace.OpenConfiguration())
    }


    /// Removes the hooks, login item and settings folder, moves the app to
    /// the Trash, and quits.
    @objc private func uninstall() {
        let alert = NSAlert()
        alert.messageText = "Uninstall Claude Touchbar?"
        alert.informativeText = "This removes its hooks from your Claude Code settings, stops it starting at login, deletes ~/.claude-touchbar, and moves the app to the Trash."
        alert.addButton(withTitle: "Uninstall")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try HookInstaller.uninstall()
        } catch {
            let failed = NSAlert()
            failed.messageText = "Couldn't remove the hooks"
            failed.informativeText = "\(error)"
            failed.runModal()
            return
        }
        let appURL = Bundle.main.bundleURL
        NSWorkspace.shared.recycle([appURL]) { _, error in
            DispatchQueue.main.async {
                if error != nil {
                    // Installed by the .pkg, the app belongs to the system, so
                    // macOS needs your password to trash it: let Finder do that.
                    NSWorkspace.shared.activateFileViewerSelecting([appURL])
                    let done = NSAlert()
                    done.messageText = "Almost done"
                    done.informativeText = "Claude Touchbar is disconnected from Claude Code. Drag it from Applications to the Trash to finish (macOS may ask for your password)."
                    done.runModal()
                }
                NSApp.terminate(nil)
            }
        }
    }

}
