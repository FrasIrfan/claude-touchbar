import Foundation

/// Reads Grok's own log (`~/.grok/logs/unified.jsonl`) for one `agent`
/// process. Grok sends no hooks, but it logs every turn with its pid:
/// `agent-host live turn started` and `turn.complete` (with `elapsed_ms`).
enum GrokLog {
    struct State: Equatable {
        var working = false
        var workStart: Date?
        var lastDuration: TimeInterval?
    }

    private static var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    static func state(pid: Int32) -> State {
        var state = State()
        let url = home.appendingPathComponent(".grok/logs/unified.jsonl")
        guard let handle = try? FileHandle(forReadingFrom: url) else { return state }
        defer { try? handle.close() }
        // The tail is enough: the newest turn event of a live process is recent.
        let size = (try? handle.seekToEnd()) ?? 0
        let window: UInt64 = 512 * 1024
        try? handle.seek(toOffset: size > window ? size - window : 0)
        guard let data = try? handle.readToEnd(), let text = String(data: data, encoding: .utf8) else { return state }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let pidTag = "\"pid\":\(pid),"
        for line in text.split(separator: "\n") where line.contains(pidTag) {
            guard line.contains("turn started") || line.contains("turn.complete") || line.contains("stop a turn"),
                  let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let msg = obj["msg"] as? String else { continue }
            let ts = (obj["ts"] as? String).flatMap { iso.date(from: $0) }
            switch msg {
            case "agent-host live turn started":
                state.working = true
                state.workStart = ts
            case "turn.complete", "agent-host asked the daemon to stop a turn":
                state.working = false
                if let ms = (obj["ctx"] as? [String: Any])?["elapsed_ms"] as? Double {
                    state.lastDuration = ms / 1000
                } else if let start = state.workStart, let ts {
                    state.lastDuration = ts.timeIntervalSince(start)
                }
                state.workStart = nil
            default:
                break
            }
        }
        return state
    }

    /// "grok-4.7 · medium" from `~/.grok/config.toml`, when set there.
    static func modelLabel() -> String? {
        let url = home.appendingPathComponent(".grok/config.toml")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        var inModels = false
        var model: String?
        var effort: String?
        for raw in text.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") { inModels = line == "[models]"; continue }
            guard inModels, let eq = line.firstIndex(of: "=") else { continue }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            if key == "default" { model = value.components(separatedBy: "[").first }
            if key == "default_reasoning_effort" { effort = value }
        }
        guard let model, !model.isEmpty else { return nil }
        return [model, effort].compactMap { $0 }.joined(separator: " · ")
    }
}
