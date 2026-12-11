import Foundation

/// How a Claude Code turn ended when no hook said so. Claude Code runs no hook
/// when you cancel with Esc, or when a /compact you typed finishes or is
/// cancelled, but it writes each of these to the session's transcript:
///  - "[Request interrupted by user]" (or "… for tool use"): you cancelled
///  - a compact_boundary entry: a compaction finished, manual or automatic
///  - the record of a local command: the /compact command ended
enum TranscriptTail {
    enum TurnEnd: Equatable {
        /// Claude wrote a reply after that time: still at it.
        case working
        case interrupted
        case compacted(manual: Bool)
        /// /compact ended without compacting (cancelled, or nothing to do).
        case compactEnded
    }

    /// Reads the end of the transcript and returns how the turn ended, looking
    /// only at entries written after `after` (the session's last hook), so a
    /// prompt you just sent is never taken for the turn you cancelled before
    /// it. Returns nil when nothing that matters was written after `after`.
    static func turnEnd(path: String, after: Date, compacting: Bool) -> TurnEnd? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        let size = handle.seekToEndOfFile()
        // Big tool results make long lines; the last 512 KB is plenty.
        let window: UInt64 = 512 * 1024
        handle.seek(toFileOffset: size > window ? size - window : 0)
        let data = handle.readDataToEndOfFile()
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        var lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        if size > window, !lines.isEmpty { lines.removeFirst() }  // cut in the middle

        var sawLocalCommand = false
        for line in lines.reversed() {
            // Only parse the lines that can matter.
            let isAssistant = line.contains("\"type\":\"assistant\"")
            let isInterrupt = line.contains("[Request interrupted by user")
            let isBoundary = line.contains("\"compact_boundary\"")
            let isLocal = line.contains("<local-command-caveat>")
            guard isAssistant || isInterrupt || isBoundary || isLocal,
                  let entry = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let stamp = (entry["timestamp"] as? String).flatMap(parseDate) else { continue }
            // Everything from here back is older than the last hook.
            if stamp <= after { return sawLocalCommand ? .compactEnded : nil }
            let type = entry["type"] as? String
            if type == "assistant" { return sawLocalCommand ? .compactEnded : .working }
            if type == "system", entry["subtype"] as? String == "compact_boundary" {
                let trigger = (entry["compactMetadata"] as? [String: Any])?["trigger"] as? String
                return .compacted(manual: trigger != "auto" || sawLocalCommand)
            }
            if type == "user", isInterrupt, startsWithInterrupt(entry) { return .interrupted }
            if type == "user", isLocal, compacting { sawLocalCommand = true }
        }
        return sawLocalCommand ? .compactEnded : nil
    }

    /// The user entry Claude Code writes when you cancel, as plain text or as
    /// the text of its first content item. Not a prompt that quotes it.
    private static func startsWithInterrupt(_ entry: [String: Any]) -> Bool {
        guard let message = entry["message"] as? [String: Any] else { return false }
        var text: String?
        if let s = message["content"] as? String { text = s }
        if let items = message["content"] as? [[String: Any]] {
            text = items.compactMap { $0["text"] as? String }.first
        }
        return text?.hasPrefix("[Request interrupted by user") ?? false
    }

    private static let formatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let plainFormatter = ISO8601DateFormatter()

    private static func parseDate(_ s: String) -> Date? {
        formatter.date(from: s) ?? plainFormatter.date(from: s)
    }
}
