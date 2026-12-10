import AppKit

/// Owns Claude Touchbar's Touch Bar presence:
///
///   collapsed (default): your normal Touch Bar, plus the Claude critter in the
///                        Control Strip while a Claude session is alive.
///   expanded (tap it):   [esc] [✳] [Thinking… 2m 14s] [Opus 5.5] [high effort] [◎]
///   picker (tap model/effort): [‹] [Model] [Fable 5.2 | Opus 5.5 | …]  (scrolls)
///   usage (tap ◎):       [‹] [Usage] [5-hour ▓▓░ 23% · resets in 2h] [Week ▓▓▓░ 41% · resets Fri]
///   permission (auto):   [esc] [✳] [Needs permission] [Allow Once] [Always Allow] [Reject]
final class TouchBarController: NSObject, NSTouchBarDelegate,
                                NSScrubberDataSource, NSScrubberDelegate, NSScrubberFlowLayoutDelegate {
    enum Status: Equatable {
        case ready, thinking, permission, attention, done

        var glyphState: ClaudeGlyphView.State {
            switch self {
            case .thinking: return .thinking
            case .permission, .attention: return .permission
            case .ready, .done: return .done
            }
        }
    }

    /// What fills the full-width bar: a model/effort picker, or plan usage.
    private enum Picker { case none, model, effort, usage }

    private let sessionInfo: SessionInfo
    private let config = Config.load()
    private var status: Status = .ready

    // Elapsed-time tracking for the current piece of work.
    private var workStart: Date?
    private var lastDuration: TimeInterval?
    private var ticker: Timer?

    private var trayItem: NSCustomTouchBarItem?
    private var trayGlyph: ClaudeGlyphView?
    private var expandedBar: NSTouchBar?
    private var expandedGlyph: ClaudeGlyphView?
    private var statusLabel: NSTextField?
    private var modelButton: NSButton?
    /// Model line shown, not tappable, for agents other than Claude.
    private var agentDetail: String?
    private var effortButton: NSButton?
    private var usageButton: NSButton?
    private var fiveHourMeter: UsageMeterView?
    private var weekMeter: UsageMeterView?
    /// True when we opened the bar ourselves for a permission prompt, so we
    /// know to close it again once it's answered.
    private var autoOpened = false

    /// Who the bar is showing. Claude keeps the pixel critter; other agents
    /// get their own mark, and the usage ring follows this agent.
    var agent: AgentKind = .claude
    private var plans: [AgentKind: PlanUsage] = [:]

    /// Bundle id of the app the active session runs in (from hooks).
    var hostApp: String?
    /// The tool the current permission prompt is about, e.g. "Bash".
    var permissionTool: String?

    private var picker: Picker = .none
    private var pickerOptions: [String] = []

    /// Latest plan usage from Claude Code's status line (nil on API billing).
    private var usage: PlanUsage? = PlanUsage.load()

    init(sessionInfo: SessionInfo) {
        self.sessionInfo = sessionInfo
        super.init()
        SystemModalTouchBar.showCloseBox()
        sessionInfo.onUpdate = { [weak self] in self?.refreshLabels() }
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            _ = self.isExpandedVisible   // notices a ✕ close and restores the icon
            self.refreshLabels()
        }
    }

    // MARK: - Control Strip icon

    func showTrayIcon() {
        if let item = trayItem {
            // macOS drops the icon when a system-modal bar is closed (✕) and
            // doesn't say so: put it back on every event, it's harmless.
            SystemModalTouchBar.addToControlStrip(item)
            return
        }
        let item = NSCustomTouchBarItem(identifier: .tray)
        let button = NSButton(title: "", target: self, action: #selector(tapTray))
        button.isBordered = false
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 36).isActive = true
        let glyph = ClaudeGlyphView(frame: NSRect(x: 3, y: 0, width: 30, height: 30))
        glyph.autoresizingMask = [.minXMargin, .maxXMargin, .minYMargin, .maxYMargin]
        glyph.agent = agent
        glyph.state = status.glyphState
        button.addSubview(glyph)
        item.view = button
        trayItem = item
        trayGlyph = glyph
        SystemModalTouchBar.addToControlStrip(item)
        reassertTrayIcon(after: 1)   // the very first add doesn't always show
    }

    func hideTrayIcon() {
        if let bar = expandedBar { SystemModalTouchBar.dismiss(bar) }
        clearExpanded()
        if let item = trayItem { SystemModalTouchBar.removeFromControlStrip(item) }
        trayItem = nil
        trayGlyph = nil
    }

    // MARK: - Status

    private var isBusy: Bool { status == .thinking || status == .permission || status == .attention }

    /// Show one agent. A permission prompt still opens the answer buttons;
    /// `.attention` only blinks the icon (T3 is waiting, but the answer is a
    /// click in that app, not a key we should type).
    func present(agent: AgentKind, status: Status, host: String?, tool: String?,
                 workStart: Date? = nil, lastDuration: TimeInterval? = nil, detail: String? = nil) {
        let detailChanged = detail != agentDetail
        agentDetail = detail
        let agentChanged = self.agent != agent
        self.agent = agent
        hostApp = host
        if let tool { permissionTool = tool }
        showTrayIcon()
        trayGlyph?.agent = agent
        expandedGlyph?.agent = agent
        if let plan = plans[agent], plan != usage {
            updateUsage(plan, replace: true)
        }
        let statusChanged = status != self.status
        if statusChanged { setStatus(status) }
        // The source owns the timer: a tab switch must not restart it.
        let timerChanged = (status == .thinking && workStart != nil && workStart != self.workStart)
            || (status == .done && lastDuration != nil && lastDuration != self.lastDuration)
        if status == .thinking, let workStart { self.workStart = workStart }
        if status == .done, let lastDuration { self.lastDuration = lastDuration }
        trayGlyph?.agent = agent
        trayGlyph?.state = self.status.glyphState
        expandedGlyph?.agent = agent
        expandedGlyph?.state = self.status.glyphState
        if (agentChanged || (detailChanged && agent != .claude)) && isExpandedVisible && self.status != .permission {
            expand()
        } else if (agentChanged && !statusChanged) || timerChanged {
            refreshLabels()
        }
    }

    /// Latest plan numbers for an agent, usually from T3's cache.
    func noteUsage(_ plan: PlanUsage, for agent: AgentKind) {
        guard plans[agent] != plan else { return }
        plans[agent] = plan
        guard agent == self.agent else { return }
        updateUsage(plan, replace: true)
    }

    /// Whether our expanded bar is really on screen. Closing it with the
    /// system ✕ doesn't tell us, so ask the bar rather than trust expandedBar.
    private var isExpandedVisible: Bool {
        guard let bar = expandedBar else { return false }
        if bar.isVisible { return true }
        // Closed behind our back (the system ✕): forget it, and put the
        // icon back, since macOS takes it out of the Control Strip then.
        ActivityLog.write("bar was closed with ✕")
        clearExpanded()
        picker = .none
        reassertTrayIcon()
        return false
    }

    func setStatus(_ new: Status) {
        let old = status
        guard new != old else { return }
        status = new

        // Timer: a fresh piece of work starts when Claude begins thinking
        // after being idle/done; a permission pause doesn't reset it.
        if new == .thinking && (old == .ready || old == .done) {
            workStart = Date()
            lastDuration = nil
        }
        if new == .done, let start = workStart {
            lastDuration = Date().timeIntervalSince(start)
            workStart = nil
        }

        // Haptic nudge when Claude needs you or has finished.
        if new == .permission {
            Haptics.nudge(times: 2)
        } else if new == .attention && old != .permission {
            Haptics.nudge(times: 1)
        } else if new == .done && (old == .thinking || old == .permission || old == .attention) {
            Haptics.nudge(times: 1)
        }

        trayGlyph?.state = new.glyphState
        expandedGlyph?.state = new.glyphState

        if new == .permission {
            // Pop open with answer buttons, unless already showing them.
            autoOpened = !isExpandedVisible || autoOpened
            picker = .none
            expand()
        } else if old == .permission {
            permissionTool = nil
            // Answered (here or in the terminal): close if we opened it,
            // otherwise swap back to the normal expanded layout.
            if autoOpened { collapse() } else if isExpandedVisible { expand() }
            autoOpened = false
        }

        // Model/effort can only be changed while Claude is idle: if it starts
        // working while a picker is open, go back to the status view.
        if isBusy && (picker == .model || picker == .effort) && new != .permission && isExpandedVisible {
            picker = .none
            expand()
        }
        refreshLabels()
    }

    private var statusText: String {
        // Other agents use the same words as Claude, after their name.
        let prefix = agent == .claude ? "" : agent.displayName + " · "
        var text: String
        switch status {
        case .ready: text = "Ready"
        case .attention: text = "Needs you"
        case .permission:
            text = "Needs permission"
            if let tool = permissionTool { text += " · " + Self.toolLabel(tool) }
        case .thinking:
            text = "Thinking…"
            if let start = workStart { text += " " + Self.format(Date().timeIntervalSince(start)) }
        case .done:
            text = "Done ✓"
            if let d = lastDuration { text += " " + Self.format(d) }
        }
        return prefix + text
    }

    private func refreshLabels() {
        statusLabel?.stringValue = statusText
        statusLabel?.textColor = agent.color
        modelButton?.title = sessionInfo.modelName
        effortButton?.title = sessionInfo.effortName
        // Greyed out while Claude is working; tappable once it's idle.
        modelButton?.isEnabled = !isBusy
        effortButton?.isEnabled = !isBusy
        // Usage: the ring, and the meters' "resets in …" countdown.
        usageButton?.image = UsageRing.image(usage)
        fiveHourMeter?.usageWindow = usage?.fiveHour
        weekMeter?.usageWindow = usage?.sevenDay
    }

    /// New numbers from the status line. Called on the main thread.
    func updateUsage(_ new: PlanUsage, replace: Bool = false) {
        let merged = replace ? new : new.merged(into: usage)
        let firstTime = usage == nil
        usage = merged
        merged.save()
        // The ring only appears once there are numbers: add it if the bar is open.
        if firstTime && isExpandedVisible && picker == .none && status != .permission { expand() }
        refreshLabels()
    }

    /// "mcp__github__create_issue" → "github create_issue"; others as-is.
    static func toolLabel(_ tool: String) -> String {
        let label = tool.hasPrefix("mcp__") ? tool.dropFirst(5).replacingOccurrences(of: "__", with: " ") : tool
        // Keep it short so the three answer buttons always fit.
        return label.count > 18 ? label.prefix(17) + "…" : label
    }

    static func format(_ t: TimeInterval) -> String {
        let s = Int(t)
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m \(s % 60)s" }
        return "\(s / 3600)h \((s % 3600) / 60)m"
    }

    // MARK: - Expanded view

    @objc private func tapTray() {
        ActivityLog.write("tap tray status=\(status) barShowing=\(isExpandedVisible)")
        autoOpened = false
        picker = .none
        expand()
    }

    private func expand() {
        if let bar = expandedBar { SystemModalTouchBar.dismiss(bar) }
        clearExpanded()
        let bar = NSTouchBar()
        bar.delegate = self
        if status == .permission {
            bar.defaultItemIdentifiers = [.escKey, .glyph, .status, .flexibleSpace,
                                          .allowOnce, .alwaysAllow, .reject]
        } else if picker == .usage {
            bar.defaultItemIdentifiers = [.back, .usageTitle, .fixedSpaceLarge, .fiveHourMeter, .fixedSpaceLarge, .weekMeter]
        } else if picker != .none {
            bar.defaultItemIdentifiers = [.back, .pickerTitle, .scrubber]
        } else if agent != .claude {
            // Model and effort type into Claude. Other agents only get status
            // and, when T3 has numbers for them, the usage ring.
            bar.defaultItemIdentifiers = [.escKey, .glyph, .status]
                + (agentDetail == nil ? [] : [.modelButton])
                + (usage == nil ? [] : [.usageButton])
        } else {
            bar.defaultItemIdentifiers = [.escKey, .glyph, .status, .modelButton, .effortButton]
                + (usage == nil ? [] : [.usageButton])
        }
        expandedBar = bar
        SystemModalTouchBar.present(bar, trayIdentifier: NSTouchBarItem.Identifier.tray.rawValue,
                                    fullWidth: picker != .none)
    }

    private func collapse() {
        if let bar = expandedBar { SystemModalTouchBar.minimize(bar) }
        clearExpanded()
        picker = .none
        reassertTrayIcon()
    }

    /// Puts the icon back in the Control Strip shortly after a change, when
    /// macOS may have dropped it.
    private func reassertTrayIcon(after delay: TimeInterval = 0.4) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            if let item = self?.trayItem { SystemModalTouchBar.addToControlStrip(item) }
        }
    }

    private func clearExpanded() {
        expandedBar = nil
        expandedGlyph = nil
        statusLabel = nil
        modelButton = nil
        effortButton = nil
        usageButton = nil
        fiveHourMeter = nil
        weekMeter = nil
    }

    func touchBar(_ touchBar: NSTouchBar,
                  makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        switch identifier {
        case .escKey:
            // A system-modal bar hides the physical Esc, so draw our own.
            return button(identifier, "esc", #selector(pressEscape))
        case .glyph:
            let item = NSCustomTouchBarItem(identifier: identifier)
            let glyph = ClaudeGlyphView(frame: NSRect(x: 0, y: 0, width: 30, height: 30))
            glyph.agent = agent
            glyph.state = status.glyphState
            expandedGlyph = glyph
            item.view = glyph
            return item
        case .status:
            let item = label(identifier, statusText, weight: .medium, color: agent.color)
            statusLabel = item.view as? NSTextField
            return item
        case .modelButton:
            if agent != .claude {
                // Shown only: the model is set in that agent, not typed from here.
                let item = button(identifier, agentDetail ?? "", #selector(openModelPicker))
                (item.view as? NSButton)?.isEnabled = false
                return item
            }
            let item = button(identifier, sessionInfo.modelName, #selector(openModelPicker))
            modelButton = item.view as? NSButton
            modelButton?.isEnabled = !isBusy
            return item
        case .effortButton:
            let item = button(identifier, sessionInfo.effortName, #selector(openEffortPicker))
            effortButton = item.view as? NSButton
            effortButton?.isEnabled = !isBusy
            return item
        case .usageButton:
            // A small ring instead of a text pill: plan usage at a glance.
            let item = NSCustomTouchBarItem(identifier: identifier)
            let button = NSButton(image: UsageRing.image(usage), target: self, action: #selector(openUsage))
            button.imagePosition = .imageOnly
            button.translatesAutoresizingMaskIntoConstraints = false
            button.widthAnchor.constraint(equalToConstant: 44).isActive = true
            item.view = button
            usageButton = button
            return item
        case .usageTitle:
            return label(identifier, "Usage", weight: .medium, color: UsageColors.coral)
        case .fiveHourMeter, .weekMeter:
            let item = NSCustomTouchBarItem(identifier: identifier)
            let meter = UsageMeterView()
            if identifier == .fiveHourMeter {
                meter.title = "5-hour"
                meter.usageWindow = usage?.fiveHour
                fiveHourMeter = meter
            } else {
                meter.title = "Week"
                meter.usageWindow = usage?.sevenDay
                weekMeter = meter
            }
            item.view = meter
            return item
        case .allowOnce:
            return button(identifier, "Allow Once", #selector(allowOnce))
        case .alwaysAllow:
            return button(identifier, "Always Allow", #selector(alwaysAllow))
        case .reject:
            let item = button(identifier, "Reject", #selector(reject))
            (item.view as? NSButton)?.bezelColor = NSColor(srgbRed: 0.45, green: 0.15, blue: 0.12, alpha: 1)
            return item
        case .back:
            return button(identifier, "‹ Back", #selector(closePicker))
        case .pickerTitle:
            return label(identifier, picker == .model ? "Model" : "Effort", weight: .medium,
                         color: NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1))
        case .scrubber:
            let item = NSCustomTouchBarItem(identifier: identifier)
            let scrubber = NSScrubber()
            scrubber.register(OptionItemView.self, forItemIdentifier: .option)
            let layout = NSScrubberFlowLayout()
            layout.itemSpacing = 6
            scrubber.scrubberLayout = layout
            scrubber.mode = .free                       // swipe to scroll when it overflows
            scrubber.itemAlignment = .none
            scrubber.showsAdditionalContentIndicators = true
            scrubber.dataSource = self
            scrubber.delegate = self
            scrubber.translatesAutoresizingMaskIntoConstraints = false
            scrubber.widthAnchor.constraint(equalToConstant: 780).isActive = true
            scrubber.reloadData()
            item.view = scrubber
            return item
        default:
            return nil
        }
    }

    private func button(_ id: NSTouchBarItem.Identifier, _ title: String, _ action: Selector) -> NSCustomTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: id)
        item.view = NSButton(title: title, target: self, action: action)
        return item
    }

    private func label(_ id: NSTouchBarItem.Identifier, _ text: String,
                       weight: NSFont.Weight, color: NSColor) -> NSCustomTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: id)
        let field = NSTextField(labelWithString: text)
        field.font = .monospacedDigitSystemFont(ofSize: 14, weight: weight)
        field.textColor = color
        item.view = field
        return item
    }

    // MARK: - Model / effort picker

    @objc private func openModelPicker() { openPicker(.model) }
    @objc private func openEffortPicker() { openPicker(.effort) }

    private func openPicker(_ kind: Picker) {
        ActivityLog.write("open picker \(kind) status=\(status)")
        guard !isBusy else { return }   // only while Claude is idle
        picker = kind
        pickerOptions = kind == .model ? config.models : config.efforts
        expand()
    }

    /// Usage can be looked at any time, even while Claude is working.
    @objc private func openUsage() {
        ActivityLog.write("open usage status=\(status)")
        guard status != .permission else { return }
        picker = .usage
        expand()
    }

    /// Show a picker without a physical tap (used by the local debug event).
    func debugOpenPicker(_ which: String) {
        showTrayIcon()
        switch which {
        case "usage": openUsage()
        case "bar": tapTray()
        default: openPicker(which == "effort" ? .effort : .model)
        }
    }

    @objc private func closePicker() {
        picker = .none
        expand()
    }

    private var currentPickerIndex: Int? {
        switch picker {
        case .model: return sessionInfo.model.flatMap { pickerOptions.firstIndex(of: $0) }
        case .effort: return sessionInfo.effort.flatMap { pickerOptions.firstIndex(of: $0) }
        case .none, .usage: return nil
        }
    }

    private func optionTitle(_ index: Int) -> String {
        let option = pickerOptions[index]
        return picker == .model ? SessionInfo.displayName(option) : option
    }

    func numberOfItems(for scrubber: NSScrubber) -> Int { pickerOptions.count }

    func scrubber(_ scrubber: NSScrubber, viewForItemAt index: Int) -> NSScrubberItemView {
        let view = scrubber.makeItem(withIdentifier: .option, owner: nil) as? OptionItemView
            ?? OptionItemView(frame: .zero)
        view.configure(title: optionTitle(index), isCurrent: index == currentPickerIndex)
        return view
    }

    func scrubber(_ scrubber: NSScrubber, layout: NSScrubberFlowLayout, sizeForItemAt index: Int) -> NSSize {
        let width = (optionTitle(index) as NSString)
            .size(withAttributes: [.font: NSFont.systemFont(ofSize: 15)]).width
        return NSSize(width: max(70, width + 30), height: 30)
    }

    func scrubber(_ scrubber: NSScrubber, didSelectItemAt index: Int) {
        ActivityLog.write("selected index \(index) status=\(status) picker=\(picker)")
        guard index >= 0 && index < pickerOptions.count, !isBusy else { return }
        let option = pickerOptions[index]
        let command: String
        if picker == .model {
            command = "/model \(option)"
            sessionInfo.model = option          // show it right away
        } else {
            command = "/effort \(option)"
            sessionInfo.effort = option
        }
        sendToTerminal([command])
        picker = .none
        expand()
    }

    // MARK: - Keystrokes into the terminal

    @objc private func pressEscape() { KeySender.tap(KeySender.escape) }

    @objc private func allowOnce() { answer("Allow Once") { KeySender.type("1") } }
    @objc private func alwaysAllow() { answer("Always Allow") { KeySender.type("2") } }
    @objc private func reject() { answer("Reject") { KeySender.tap(KeySender.escape) } }

    private func answer(_ name: String, _ send: @escaping () -> Void) {
        ActivityLog.write("answer: \(name) status=\(status)")
        // Only answer a prompt that's actually waiting; otherwise the key
        // would land in Claude's message box as a stray "1" or "2".
        guard status == .permission else {
            ActivityLog.write("STOP: no permission prompt is waiting")
            collapse()
            return
        }
        if withTerminalFrontmost(send) { setStatus(.thinking) }
    }

    /// Types each command and presses Return, one after another.
    private func sendToTerminal(_ commands: [String]) {
        _ = withTerminalFrontmost {
            for (i, command) in commands.enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5 * Double(i)) {
                    KeySender.typeCommand(command)
                }
            }
        }
    }

    /// Keystrokes go to the frontmost app, so make sure the app Claude runs in
    /// (Terminal, Cursor, VS Code…) is in front first — never type elsewhere.
    @discardableResult
    private func withTerminalFrontmost(_ send: @escaping () -> Void) -> Bool {
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil"
        ActivityLog.write("send: trusted=\(KeySender.isTrusted) front=\(front) claudeRunsIn=\(hostApp ?? "unknown")")
        // Without Accessibility permission macOS silently drops our keystrokes:
        // say so on the bar and open the right Settings page instead.
        guard KeySender.isTrusted else {
            ActivityLog.write("STOP: no Accessibility permission")
            KeySender.ensureTrusted()
            KeySender.openAccessibilitySettings()
            statusLabel?.stringValue = "Allow Claude Touchbar in Accessibility"
            Haptics.nudge(times: 3)
            return false
        }
        // Prefer the app this Claude session reported; else any known terminal.
        let candidates = (hostApp.map { [$0] } ?? []) + config.terminalBundleIDs
        guard let targetID = candidates.first(where: {
            !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty
        }), let target = NSRunningApplication.runningApplications(withBundleIdentifier: targetID).first else {
            ActivityLog.write("STOP: no app running Claude found")
            statusLabel?.stringValue = "Can't find Claude's window"
            return false
        }
        if front == targetID {
            ActivityLog.write("typing into \(target.localizedName ?? targetID) (already in front)")
            send()
            return true
        }
        ActivityLog.write("switching to \(target.localizedName ?? targetID) first")
        target.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            let nowFront = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil"
            if nowFront == targetID {
                ActivityLog.write("typing into \(target.localizedName ?? targetID)")
                send()
            } else {
                ActivityLog.write("STOP: could not bring \(targetID) to front (front is \(nowFront))")
            }
        }
        return true
    }
}

/// One picker option, drawn like a Touch Bar button; the current choice is
/// filled in Claude orange.
final class OptionItemView: NSScrubberItemView {
    private let label = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 6
        label.alignment = .center
        label.font = .systemFont(ofSize: 15)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(title: String, isCurrent: Bool) {
        label.stringValue = title
        label.textColor = .white
        label.font = .systemFont(ofSize: 15, weight: isCurrent ? .semibold : .regular)
        layer?.backgroundColor = (isCurrent
            ? NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1)
            : NSColor(white: 0.24, alpha: 1)).cgColor
    }
}

/// Small activity log at ~/.claude-touchbar/activity.log for troubleshooting taps.
enum ActivityLog {
    static func write(_ line: String) {
        let url = Config.directory.appendingPathComponent("activity.log")
        let stamp = ISO8601DateFormatter().string(from: Date())
        let text = "\(stamp) \(line)\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(text.utf8))
            handle.closeFile()
        } else {
            try? text.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}

/// Force Touch trackpad feedback. macOS only plays it while a finger is
/// resting on the trackpad.
enum Haptics {
    static func nudge(times: Int) {
        for i in 0..<times {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18 * Double(i)) {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            }
        }
    }
}

private extension NSTouchBarItem.Identifier {
    static let tray = Self("com.frasirfan.claudetouchbar.tray")
    static let escKey = Self("com.frasirfan.claudetouchbar.esc")
    static let glyph = Self("com.frasirfan.claudetouchbar.glyph")
    static let status = Self("com.frasirfan.claudetouchbar.status")
    static let modelButton = Self("com.frasirfan.claudetouchbar.model")
    static let effortButton = Self("com.frasirfan.claudetouchbar.effort")
    static let usageButton = Self("com.frasirfan.claudetouchbar.usage")
    static let usageTitle = Self("com.frasirfan.claudetouchbar.usage.title")
    static let fiveHourMeter = Self("com.frasirfan.claudetouchbar.usage.five-hour")
    static let weekMeter = Self("com.frasirfan.claudetouchbar.usage.week")
    static let allowOnce = Self("com.frasirfan.claudetouchbar.permission.allow-once")
    static let alwaysAllow = Self("com.frasirfan.claudetouchbar.permission.always-allow")
    static let reject = Self("com.frasirfan.claudetouchbar.permission.reject")
    static let back = Self("com.frasirfan.claudetouchbar.picker.back")
    static let pickerTitle = Self("com.frasirfan.claudetouchbar.picker.title")
    static let scrubber = Self("com.frasirfan.claudetouchbar.picker.scrubber")
}

private extension NSUserInterfaceItemIdentifier {
    static let option = Self("com.frasirfan.claudetouchbar.picker.option")
}
