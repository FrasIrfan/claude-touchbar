import Cocoa

/// Whether keyboard focus is in a terminal, so an Esc pressed there may have
/// cancelled Claude, and not closed a search box or left insert mode in an
/// editor. Answers false whenever it can't tell.
enum FocusedTerminal {
    /// Apps where every window is a terminal.
    static let terminalApps: Set<String> = [
        AgentKind.terminalBundleID, "com.googlecode.iterm2", "com.mitchellh.ghostty",
        "com.github.wez.wezterm", "net.kovidgoyal.kitty", "org.alacritty",
        "dev.warp.Warp-Stable", "co.zeit.hyper",
    ]

    /// Editors built on VS Code. Their accessibility tree says which part has
    /// focus: the terminal panel's element carries the class integrated-terminal.
    static let codeEditors: Set<String> = [
        AgentKind.cursorBundleID, "com.microsoft.VSCode", "com.microsoft.VSCodeInsiders",
        "com.exafunction.windsurf", "com.vscodium",
    ]

    private static let terminalClasses: Set<String> = ["integrated-terminal", "terminal-wrapper", "xterm"]

    static func hasFocus(in app: NSRunningApplication) -> Bool {
        guard let id = app.bundleIdentifier else { return false }
        if terminalApps.contains(id) { return true }
        guard codeEditors.contains(id) else { return false }

        let root = AXUIElementCreateApplication(app.processIdentifier)
        guard var element = copyElement(root, kAXFocusedUIElementAttribute) else { return false }
        // The focused element is deep inside the panel: walk up to find it.
        for _ in 0..<40 {
            var classes: CFTypeRef?
            AXUIElementSetMessagingTimeout(element, 0.2)
            AXUIElementCopyAttributeValue(element, "AXDOMClassList" as CFString, &classes)
            if let list = classes as? [String], list.contains(where: terminalClasses.contains) { return true }
            guard let parent = copyElement(element, kAXParentAttribute) else { return false }
            element = parent
        }
        return false
    }

    /// An element-valued attribute, or nil. A short timeout, so a busy app
    /// can't hold up the bar.
    private static func copyElement(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        AXUIElementSetMessagingTimeout(element, 0.2)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
}
