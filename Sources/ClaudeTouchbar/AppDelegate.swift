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
    private var watchingItem: NSMenuItem?

    /// One Claude Code session. Other agents don't send these hooks; they
    /// show up from the focused window or from T3 waiting on input.
    private struct LiveSession {
        var host: String?
        var status: TouchBarController.Status
        var tool: String?
        var updated = Date()
        /// When this session's current piece of work began, and how long the
        /// last one took. Kept here so switching tabs doesn't restart the timer.
        var workStart: Date?
        var lastDuration: TimeInterval?
    }
    private var sessions: [String: LiveSession] = [:]
    private var frontBundleID: String?
    private var t3Focused: AgentKind = .claude
    private var t3Asking: AgentKind?
    private var t3Working: AgentKind?
    private var t3WorkingSince: Date?
    /// Foreground command of Terminal's selected tab, when Terminal is front.
    private var terminalCommand: String?
    /// Grok's turn state for the `agent` process in that tab, from its log.
    private var grokState: GrokLog.State?
    private var grokModels: AgentModels?
    private var grokUsageCheckedAt: Date?
    private var shown: Presentation?
    private var t3RefreshInFlight = false
    private var terminalProbeInFlight = false
    /// Terminal just came to the front and its tab isn't read yet: keep what
    /// the bar shows instead of guessing (that guess was the Claude flash).
    private var terminalProbePending = false
    /// A hide waits a moment, so passing through another app doesn't blink.
    private var pendingHide: DispatchWorkItem?

    private struct Presentation: Equatable {
        var agent: AgentKind
        var status: TouchBarController.Status
        var host: String?
        var tool: String?
        var workStart: Date? = nil
        var lastDuration: TimeInterval? = nil
        /// Model line for agents whose model we can't change from the bar.
        var models: AgentModels? = nil
    }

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
        frontBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(frontAppChanged(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.refreshT3()
        }
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.probeTerminal()
        }
        refreshT3()
        reevaluate()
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
            if let usage = PlanUsage(statusLinePayload: data) {
                touchBarController.noteUsage(usage, for: .claude)
            }
            return
        }

        // Test hook only: never counts as a session.
        if event.hookEventName == "ClaudeTouchbarDebug" {
            touchBarController.debugOpenPicker(event.message ?? "model")
            return
        }

        let sessionID = event.sessionId ?? sessions.max(by: { $0.value.updated < $1.value.updated })?.key
        if event.hookEventName != "SessionEnd", let sessionID = sessionID {
            var session = sessions[sessionID] ?? LiveSession(host: nil, status: .ready, tool: nil)
            if let host = event.touchbarHost { session.host = host }
            if let transcript = event.transcriptPath {
                sessionInfo.watch(transcriptPath: transcript)
            }
            switch event.hookEventName {
            case "SessionStart":
                session.status = .ready
            case "UserPromptSubmit", "PreToolUse", "PostToolUse":
                if session.workStart == nil || (session.status != .thinking && session.status != .permission) {
                    session.workStart = Date()
                    session.lastDuration = nil
                }
                session.status = .thinking
            case "PermissionRequest", "Notification":
                if event.isPermissionRequest {
                    session.status = .permission
                    session.tool = event.toolName ?? session.tool
                }
            case "Stop":
                session.status = .done
                session.tool = nil
                if let start = session.workStart {
                    session.lastDuration = Date().timeIntervalSince(start)
                }
                session.workStart = nil
            default:
                break
            }
            session.updated = Date()
            sessions[sessionID] = session
        }

        switch event.hookEventName {
        case "SessionEnd":
            if let id = event.sessionId { sessions.removeValue(forKey: id) }
            if sessions.isEmpty { sessionInfo.stop() }
        default:
            break
        }
        reevaluate()
    }

    @objc private func frontAppChanged(_ note: Notification) {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        frontBundleID = app?.bundleIdentifier ?? NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if frontBundleID == AgentKind.terminalBundleID {
            terminalProbePending = true
            probeTerminal()
        } else {
            terminalProbePending = false
            terminalCommand = nil
            grokState = nil
        }
        reevaluate()
    }

    private func refreshT3() {
        guard !t3RefreshInFlight else { return }
        t3RefreshInFlight = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let snap = T3Bridge.snapshot()
            DispatchQueue.main.async {
                guard let self else { return }
                self.t3RefreshInFlight = false
                let focusChanged = snap.focused != self.t3Focused || snap.asking != self.t3Asking
                let workChanged = snap.working != self.t3Working
                self.t3Focused = snap.focused
                self.t3Asking = snap.asking
                self.t3Working = snap.working
                self.t3WorkingSince = snap.workingSince
                for (agent, plan) in snap.usage {
                    self.touchBarController.noteUsage(plan, for: agent)
                }
                if focusChanged || workChanged || self.shown == nil { self.reevaluate() }
            }
        }
    }

    /// Reads what Terminal's selected tab runs (and, for Grok, its turn state).
    /// Tab and window switches inside Terminal don't change the front app, so
    /// this polls every second while Terminal is in front.
    private func probeTerminal() {
        guard frontBundleID == AgentKind.terminalBundleID else {
            terminalProbePending = false
            return
        }
        guard !terminalProbeInFlight else { return }
        terminalProbeInFlight = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let proc = TerminalForeground.command()
            let grok = proc.flatMap { $0.name == "agent" ? GrokLog.state(pid: $0.pid) : nil }
            let grokModels = grok == nil ? nil : AgentModels.grok()
            DispatchQueue.main.async {
                guard let self else { return }
                self.terminalProbeInFlight = false
                // Terminal went to the back while we were reading: drop it.
                guard self.frontBundleID == AgentKind.terminalBundleID else { return }
                let wasPending = self.terminalProbePending
                self.terminalProbePending = false
                let changed = proc?.name != self.terminalCommand || grok != self.grokState
                    || grokModels != self.grokModels
                self.terminalCommand = proc?.name
                self.grokState = grok
                self.grokModels = grokModels
                if grok != nil { self.refreshGrokUsageIfDue() }
                if changed || wasPending { self.reevaluate() }
            }
        }
    }

    /// Permission wins, then an agent that is waiting on you, then whichever
    /// agent window is in front. A Claude session running in the background
    /// stays off the bar.
    private func reevaluate() {
        if terminalProbePending && frontBundleID == AgentKind.terminalBundleID { return }
        let next = choosePresentation()
        writeStateLine(next)
        if next != nil {
            pendingHide?.cancel()
            pendingHide = nil
        }
        if next == shown { return }
        if next == nil {
            guard pendingHide == nil else { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.pendingHide = nil
                guard self.choosePresentation() == nil, self.shown != nil else { return }
                self.shown = nil
                ActivityLog.write("hide icon")
                self.watchingItem?.title = "Waiting for a focused agent"
                self.touchBarController.hideTrayIcon()
            }
            pendingHide = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
            return
        }
        shown = next
        if let next {
            ActivityLog.write("show \(next.agent.displayName) \(next.status) host=\(next.host ?? "-")")
            watchingItem?.title = "Showing \(next.agent.displayName)"
            touchBarController.present(agent: next.agent, status: next.status, host: next.host, tool: next.tool,
                                       workStart: next.workStart, lastDuration: next.lastDuration,
                                       models: next.models)
        } else {
            ActivityLog.write("hide icon")
            watchingItem?.title = "Waiting for a focused agent"
            touchBarController.hideTrayIcon()
        }
    }

    private func choosePresentation() -> Presentation? {
        if let session = sessions.values.filter({ $0.status == .permission }).max(by: { $0.updated < $1.updated }) {
            return Presentation(agent: .claude, status: .permission, host: session.host, tool: session.tool,
                                workStart: session.workStart)
        }
        if let asking = t3Asking {
            return Presentation(agent: asking, status: .attention, host: AgentKind.t3BundleID, tool: nil)
        }
        guard let front = frontBundleID else { return nil }

        // Terminal's selected tab runs Grok's `agent`: show Grok (it shares
        // Cursor's cube), even if a Claude session lives in another tab of the
        // same app. Its turns come from Grok's log, matched by pid.
        if front == AgentKind.terminalBundleID, terminalCommand == "agent" {
            let g = grokState ?? GrokLog.State()
            let status: TouchBarController.Status = g.working ? .thinking : (g.lastDuration != nil ? .done : .ready)
            return Presentation(agent: .grok, status: status, host: front, tool: nil,
                                workStart: g.workStart, lastDuration: g.lastDuration, models: grokModels)
        }
        // A Terminal tab at a plain shell prompt runs no agent: don't show a
        // Claude session that lives in another tab.
        if front == AgentKind.terminalBundleID, let cmd = terminalCommand, Self.shells.contains(cmd) {
            return nil
        }
        if let session = newestSession(hostedBy: front) {
            return Presentation(agent: .claude, status: session.status, host: session.host, tool: session.tool,
                                workStart: session.workStart, lastDuration: session.lastDuration)
        }
        if front == AgentKind.t3BundleID {
            // T3's turn table is the record of a live turn; the stream-json
            // Claude it launches can report Stop mid-turn.
            let working = t3Working == t3Focused
            if t3Focused == .claude,
               let session = sessions.values
                .filter({ $0.host == nil || $0.host == front })
                .max(by: { $0.updated < $1.updated }) {
                let status: TouchBarController.Status = working ? .thinking : session.status
                return Presentation(agent: .claude, status: status, host: session.host ?? front, tool: session.tool,
                                    workStart: working ? t3WorkingSince : session.workStart,
                                    lastDuration: session.lastDuration)
            }
            return Presentation(agent: t3Focused, status: working ? .thinking : .ready, host: front, tool: nil,
                                workStart: working ? t3WorkingSince : nil)
        }
        // The Cursor window shows Cursor's cube. A Claude session hosted in
        // that window is handled by hostedBy above and keeps the Claude glyph.
        if front == AgentKind.cursorBundleID {
            return Presentation(agent: .cursor, status: .ready, host: front, tool: nil)
        }
        return nil
    }

    private static let shells: Set<String> = ["zsh", "-zsh", "bash", "-bash", "fish", "-fish", "sh", "login"]

    /// Grok's plan usage costs a network call, so ask at most every 2 minutes,
    /// and only while a Grok tab is in front.
    private func refreshGrokUsageIfDue() {
        if let last = grokUsageCheckedAt, Date().timeIntervalSince(last) < 120 { return }
        grokUsageCheckedAt = Date()
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let plan = GrokLog.planUsage() else { return }
            DispatchQueue.main.async { self?.touchBarController.noteUsage(plan, for: .grok) }
        }
    }

    /// One line describing what the bar should show, rewritten on every
    /// reevaluate, to compare against `screencapture -b`.
    private func writeStateLine(_ p: Presentation?) {
        let line = [
            ActivityLog.stamp.string(from: Date()),
            "front=\(frontBundleID ?? "-")",
            "tab=\(terminalCommand ?? "-")",
            "t3=\(t3Focused.displayName)\(t3Working != nil ? "+running" : "")",
            p.map { "show=\($0.agent.displayName) \($0.status)" } ?? "show=none",
        ].joined(separator: " ") + "\n"
        try? line.write(to: Config.directory.appendingPathComponent("state.txt"), atomically: true, encoding: .utf8)
    }

    /// Newest Claude session whose hook named this app. `nil` matches a
    /// session that never reported a host (T3's launcher often doesn't).
    private func newestSession(hostedBy bundle: String?) -> LiveSession? {
        sessions.values
            .filter { bundle == nil ? $0.host == nil : $0.host == bundle }
            .max(by: { $0.updated < $1.updated })
    }

    private func setUpMenuBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.title = "✳"
        let menu = NSMenu()
        let watching = NSMenuItem(title: "Waiting for a focused agent", action: nil, keyEquivalent: "")
        menu.addItem(watching)
        watchingItem = watching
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
