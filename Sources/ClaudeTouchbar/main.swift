import AppKit

// Setup modes, used by the .pkg installer (and install.sh):
//   ClaudeTouchbar --install-hooks     connect to Claude Code, start at login
//   ClaudeTouchbar --uninstall-hooks   undo all of that
let args = CommandLine.arguments
if args.contains("--install-hooks") || args.contains("--uninstall-hooks") {
    do {
        if args.contains("--install-hooks") {
            try HookInstaller.install(appPath: Bundle.main.bundlePath)
            print("Connected to Claude Code: hooks added to \(HookInstaller.settingsURL.path)")
        } else {
            try HookInstaller.uninstall()
            print("Disconnected from Claude Code: hooks removed")
        }
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("Claude Touchbar setup failed: \(error)\n".utf8))
        exit(1)
    }
}

// Normal launch: a menu bar accessory — no Dock icon, no windows.
// All the interesting stuff happens on the Touch Bar.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
