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
}

extension GrokLog {
    /// Model and effort from `[models]` in `~/.grok/config.toml`. `/model`
    /// saves the default there, so this follows switches made in Grok too.
    static func currentModel() -> (model: String?, effort: String?) {
        let url = home.appendingPathComponent(".grok/config.toml")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return (nil, nil) }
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
        return (model, effort)
    }

    /// Models Grok offers, in its own order, from the list it caches.
    static func models() -> [AgentModels.Option] {
        let url = home.appendingPathComponent(".grok/agent-host/models_cache.json")
        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = root["models"] else { return [] }
        // An object keyed "0000", "0001", … in list order (or a plain list).
        let list: [[String: Any]]
        if let array = raw as? [[String: Any]] {
            list = array
        } else if let byIndex = raw as? [String: [String: Any]] {
            list = byIndex.keys.sorted().compactMap { byIndex[$0] }
        } else {
            return []
        }
        return list.compactMap { m in
            guard let id = m["name"] as? String, id != "default",
                  m["supportsAgent"] as? Bool != false else { return nil }
            let name = (m["clientDisplayName"] as? String) ?? id
            return AgentModels.Option(id: id, name: name)
        }
    }

    /// Plan usage from `agent usage --json`: one weekly window on Grok plans.
    static func planUsage() -> PlanUsage? {
        let candidates = [".local/bin/agent", ".grok/bin/agent-host"].map { home.appendingPathComponent($0).path }
        guard let exe = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return nil }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: exe)
        task.arguments = ["usage", "--json"]
        task.currentDirectoryURL = URL(fileURLWithPath: NSTemporaryDirectory())
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        do { try task.run() } catch { return nil }
        // Don't hang the poll on a slow network call.
        let deadline = Date().addingTimeInterval(20)
        while task.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        if task.isRunning { task.terminate(); return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["status"] as? String == "ok",
              let percent = (root["usedPercent"] as? NSNumber)?.doubleValue else { return nil }
        let iso = ISO8601DateFormatter()
        let reset = (root["resetsAt"] as? String).flatMap { iso.date(from: $0) }
        let window = PlanUsage.Window(percent: percent, resetsAt: reset)
        // Grok reports one window; its `period` says which.
        if root["period"] as? String == "weekly" {
            return PlanUsage(fiveHour: nil, sevenDay: window)
        }
        return PlanUsage(fiveHour: window, sevenDay: nil)
    }
}

/// Model and effort choices for an agent other than Claude, and what is set now.
struct AgentModels: Equatable {
    struct Option: Equatable {
        var id: String
        var name: String
    }
    var model: String?
    var effort: String?
    var models: [Option]
    var efforts: [String]

    var modelName: String {
        guard let model else { return "Model" }
        return models.first(where: { $0.id == model })?.name ?? model
    }
    var effortName: String { effort.map { "\($0) effort" } ?? "Effort" }

    static func grok() -> AgentModels {
        let now = GrokLog.currentModel()
        return AgentModels(model: now.model, effort: now.effort,
                           models: GrokLog.models(), efforts: ["low", "medium", "high", "xhigh"])
    }
}
