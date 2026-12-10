import Foundation

/// The foreground command of Terminal's selected tab.
/// `ps` marks that process with `+` in STAT. Tab switches do not change the
/// frontmost app, so the caller polls.
enum TerminalForeground {
    struct Process_: Equatable {
        var name: String
        var pid: Int32
    }

    static func command() -> Process_? {
        guard let tty = selectedTTY() else { return nil }
        let name = tty.hasPrefix("/dev/") ? String(tty.dropFirst(5)) : tty
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-t", name, "-o", "stat=,pid=,command="]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        do { try task.run() } catch { return nil }
        task.waitUntilExit()
        guard task.terminationStatus == 0,
              let text = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)
        else { return nil }
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3, parts[0].contains("+"), let pid = Int32(parts[1]) else { continue }
            let word = parts[2].split(separator: " ").first.map(String.init) ?? String(parts[2])
            return Process_(name: URL(fileURLWithPath: word).lastPathComponent, pid: pid)
        }
        return nil
    }

    private static func selectedTTY() -> String? {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        task.arguments = ["-e", "tell application \"Terminal\" to tty of selected tab of front window"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        do { try task.run() } catch { return nil }
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { return nil }
        let tty = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let tty, tty.hasPrefix("/dev/") else { return nil }
        return tty
    }
}
