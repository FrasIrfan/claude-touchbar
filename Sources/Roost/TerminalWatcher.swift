import AppKit
import ApplicationServices

/// Tells us the moment Terminal switches tab or window, or a tab's command
/// changes (its title changes with it), via Accessibility notifications, so
/// the tab doesn't need reading every second.
final class TerminalWatcher {
    private var observer: AXObserver?
    private var pid: pid_t = 0
    private let onChange: () -> Void
    private var pending = false

    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
    }

    /// Start watching the running Terminal (again, if it was relaunched).
    func attach() {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: AgentKind.terminalBundleID).first
        else { detach(); return }
        if app.processIdentifier == pid, observer != nil { return }
        detach()
        guard AXIsProcessTrusted() else { return }
        var obs: AXObserver?
        let callback: AXObserverCallback = { _, _, _, refcon in
            guard let refcon else { return }
            Unmanaged<TerminalWatcher>.fromOpaque(refcon).takeUnretainedValue().changed()
        }
        guard AXObserverCreate(app.processIdentifier, callback, &obs) == .success, let obs else { return }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        let me = Unmanaged.passUnretained(self).toOpaque()
        for name in [kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification,
                     kAXTitleChangedNotification, kAXWindowCreatedNotification] {
            AXObserverAddNotification(obs, element, name as CFString, me)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .defaultMode)
        observer = obs
        pid = app.processIdentifier
    }

    func detach() {
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
        observer = nil
        pid = 0
    }

    var isAttached: Bool { observer != nil }

    /// A tab switch sends several notifications at once: act on them once.
    private func changed() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.pending = false
            self?.onChange()
        }
    }
}
