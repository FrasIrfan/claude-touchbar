import AppKit

/// Private-but-stable Touch Bar hooks used by every Touch Bar customizer
/// (Pock, MTMR, Muse…). All looked up at runtime; if any disappear in a
/// future macOS, Claude Touchbar quietly does nothing instead of crashing.
///
///  - Control Strip item: a small icon in the right-hand Control Strip,
///    next to brightness/volume, that leaves the normal Touch Bar intact.
///  - System-modal bar: the expanded view shown when that icon is tapped,
///    with a ✕ close box that collapses back to the normal Touch Bar.
enum SystemModalTouchBar {
    private static let dfr = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_LAZY)

    // MARK: Control Strip

    static func addToControlStrip(_ item: NSTouchBarItem) {
        callClass(NSTouchBarItem.self, "addSystemTrayItem:", item)
        setControlStripPresence(item.identifier.rawValue, true)
    }

    static func removeFromControlStrip(_ item: NSTouchBarItem) {
        setControlStripPresence(item.identifier.rawValue, false)
        callClass(NSTouchBarItem.self, "removeSystemTrayItem:", item)
    }

    private static func setControlStripPresence(_ id: String, _ present: Bool) {
        guard let dfr, let sym = dlsym(dfr, "DFRElementSetControlStripPresenceForIdentifier") else { return }
        typealias Fn = @convention(c) (NSString, Bool) -> Void
        unsafeBitCast(sym, to: Fn.self)(id as NSString, present)
    }

    static func showCloseBox() {
        guard let dfr, let sym = dlsym(dfr, "DFRSystemModalShowsCloseBoxWhenFrontMost") else { return }
        typealias Fn = @convention(c) (Bool) -> Void
        unsafeBitCast(sym, to: Fn.self)(true)
    }

    // MARK: Expanded (system-modal) bar

    /// Default placement keeps the Control Strip (brightness, volume…) visible;
    /// fullWidth covers it so the whole Touch Bar is ours (used by the pickers).
    static func present(_ bar: NSTouchBar, trayIdentifier: String, fullWidth: Bool = false) {
        let placementSel = NSSelectorFromString("presentSystemModalTouchBar:placement:systemTrayItemIdentifier:")
        if fullWidth, let method = class_getClassMethod(NSTouchBar.self, placementSel) {
            typealias Fn = @convention(c) (AnyObject, Selector, NSTouchBar, Int64, NSString?) -> Void
            let fn = unsafeBitCast(method_getImplementation(method), to: Fn.self)
            fn(NSTouchBar.self, placementSel, bar, 1, trayIdentifier as NSString)
            return
        }
        let sel = NSSelectorFromString("presentSystemModalTouchBar:systemTrayItemIdentifier:")
        guard (NSTouchBar.self as AnyObject).responds(to: sel) else { return }
        _ = (NSTouchBar.self as AnyObject).perform(sel, with: bar, with: trayIdentifier as NSString)
    }

    /// Collapse back to the normal Touch Bar, keeping our Control Strip icon.
    static func minimize(_ bar: NSTouchBar) {
        let sel = NSSelectorFromString("minimizeSystemModalTouchBar:")
        if (NSTouchBar.self as AnyObject).responds(to: sel) {
            _ = (NSTouchBar.self as AnyObject).perform(sel, with: bar)
        } else {
            dismiss(bar)
        }
    }

    static func dismiss(_ bar: NSTouchBar) {
        callClass(NSTouchBar.self, "dismissSystemModalTouchBar:", bar)
    }

    private static func callClass(_ cls: AnyClass, _ name: String, _ arg: AnyObject) {
        let sel = NSSelectorFromString(name)
        guard (cls as AnyObject).responds(to: sel) else { return }
        _ = (cls as AnyObject).perform(sel, with: arg)
    }
}
