import AppKit
import Darwin

/// The foreground command of Terminal's selected tab.
/// Tab switches don't change the frontmost app, so the caller polls. Both
/// steps stay in this process: one compiled AppleScript for the tty, and the
/// kernel's process table for the tty's foreground process group. (Spawning
/// `osascript` and `ps` cost about 120 ms a poll.)
enum TerminalForeground {
    struct Process_: Equatable {
        var name: String
        var pid: Int32
        var tty: String
    }

    /// NSAppleScript isn't thread-safe: compile and run it on this queue only.
    private static let queue = DispatchQueue(label: "claudetouchbar.terminal-foreground")
    private static var script: NSAppleScript?

    static func command() -> Process_? {
        queue.sync {
            guard let tty = selectedTTY() else { return nil }
            return foreground(ofTTY: tty)
        }
    }

    /// Bring the Terminal tab on this tty to the front, so keys typed from
    /// the bar land in that session even when you were in another tab or app.
    @discardableResult
    static func select(tty: String, bringForward: Bool = false) -> Bool {
        queue.sync {
            let source = """
            set bringForward to \(bringForward)
            tell application "Terminal"
                repeat with w in windows
                    repeat with t in tabs of w
                        if tty of t is "\(tty)" then
                            set selected of t to true
                            set index of w to 1
                            if bringForward then activate
                            return true
                        end if
                    end repeat
                end repeat
                return false
            end tell
            """
            var error: NSDictionary?
            return NSAppleScript(source: source)?.executeAndReturnError(&error).booleanValue ?? false
        }
    }

    private static func selectedTTY() -> String? {
        if script == nil {
            script = NSAppleScript(source: "tell application \"Terminal\" to tty of selected tab of front window")
            script?.compileAndReturnError(nil)
        }
        var error: NSDictionary?
        guard let tty = script?.executeAndReturnError(&error).stringValue, tty.hasPrefix("/dev/") else { return nil }
        return tty
    }

    /// The process leading the tty's foreground group (what `ps` marks `+`).
    private static func foreground(ofTTY path: String) -> Process_? {
        var st = stat()
        guard stat(path, &st) == 0 else { return nil }
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_TTY, Int32(bitPattern: UInt32(st.st_rdev))]
        var size = 0
        guard sysctl(&mib, 4, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        let count = size / MemoryLayout<kinfo_proc>.stride
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: count + 4)
        size = procs.count * MemoryLayout<kinfo_proc>.stride
        guard sysctl(&mib, 4, &procs, &size, nil, 0) == 0 else { return nil }
        let found = procs.prefix(size / MemoryLayout<kinfo_proc>.stride)
        let fg = found.filter { $0.kp_eproc.e_tpgid > 0 && $0.kp_eproc.e_pgid == $0.kp_eproc.e_tpgid }
        // Prefer the group leader (the command you typed), not a child it ran.
        guard let p = fg.first(where: { $0.kp_proc.p_pid == $0.kp_eproc.e_pgid }) ?? fg.first else { return nil }
        let pid = p.kp_proc.p_pid
        return Process_(name: name(of: pid) ?? comm(p), pid: pid, tty: path)
    }

    /// The name the command was run by (argv[0]), as `ps` shows it. The file
    /// name can differ: Claude Code's binary is named after its version.
    private static func name(of pid: Int32) -> String? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buf, &size, nil, 0) == 0 else { return nil }
        // Layout: argc (Int32), exec path, NULs, argv[0], …
        var i = MemoryLayout<Int32>.size
        while i < size, buf[i] != 0 { i += 1 }      // exec path
        while i < size, buf[i] == 0 { i += 1 }      // padding
        let start = i
        while i < size, buf[i] != 0 { i += 1 }      // argv[0]
        guard i > start else { return nil }
        let argv0 = String(decoding: buf[start..<i], as: UTF8.self)
        return (argv0 as NSString).lastPathComponent
    }

    private static func comm(_ p: kinfo_proc) -> String {
        var c = p.kp_proc.p_comm
        return withUnsafeBytes(of: &c) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
    }
}
