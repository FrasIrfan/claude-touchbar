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

    /// Turn state of every pid seen so far, and how far into the log we read.
    /// Each poll reads only the bytes added since the last one (the old way
    /// re-read and parsed 512 KB every second).
    private static var states: [Int32: State] = [:]
    /// Grok session id each `agent` pid runs, from the log's `sid` field: the
    /// key that matches a Terminal tab to Grok's hook events.
    private static var sessions: [Int32: String] = [:]
    private static var offset: UInt64 = 0
    private static var partial = Data()
    private static let lock = NSLock()
    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func state(pid: Int32) -> State {
        lock.lock()
        defer { lock.unlock() }
        readNewLines()
        return states[pid] ?? State()
    }

    static func sessionID(pid: Int32) -> String? {
        lock.lock()
        defer { lock.unlock() }
        readNewLines()
        return sessions[pid]
    }

    /// "20.1M tokens" for a Grok session, from its usage file.
    static func tokensLabel(session: String) -> String? {
        let url = home.appendingPathComponent(".grok/agent-host/sessions/\(session)/usage.json")
        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let total = ((root["session"] as? [String: Any])?["totalTokens"] as? NSNumber)?.doubleValue,
              total > 0 else { return nil }
        switch total {
        case 1_000_000...: return String(format: "%.1fM tokens", total / 1_000_000)
        case 1_000...: return String(format: "%.0fk tokens", total / 1_000)
        default: return "\(Int(total)) tokens"
        }
    }

    private static func readNewLines() {
        let url = home.appendingPathComponent(".grok/logs/unified.jsonl")
        guard let handle = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        if size < offset {                       // rotated or truncated: start over
            offset = 0
            partial = Data()
            states = [:]
        }
        if size == offset { return }
        // First read: the tail is enough, a live turn is recent.
        if offset == 0 && size > 512 * 1024 { offset = size - 512 * 1024 }
        try? handle.seek(toOffset: offset)
        guard let chunk = try? handle.readToEnd() else { return }
        offset += UInt64(chunk.count)
        var data = partial + chunk
        // Keep a line cut off at the end for the next read.
        if let lastNewline = data.lastIndex(of: 0x0A) {
            partial = data.subdata(in: data.index(after: lastNewline)..<data.endIndex)
            data = data.subdata(in: data.startIndex..<data.index(after: lastNewline))
        } else {
            partial = data
            return
        }
        guard let text = String(data: data, encoding: .utf8) else { return }
        for line in text.split(separator: "\n") {
            if let (pid, sid) = pidAndSession(line) { sessions[pid] = sid }
            guard line.contains("turn started") || line.contains("turn.complete") || line.contains("stop a turn"),
                  let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let msg = obj["msg"] as? String,
                  let pid = (obj["pid"] as? NSNumber)?.int32Value else { continue }
            let ts = (obj["ts"] as? String).flatMap { iso.date(from: $0) }
            var state = states[pid] ?? State()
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
                continue
            }
            states[pid] = state
        }
    }

    /// `"pid":123,` and `"sid":"…"` without parsing the whole JSON line.
    private static func pidAndSession(_ line: Substring) -> (Int32, String)? {
        guard let sidRange = line.range(of: "\"sid\":\""),
              let pidRange = line.range(of: "\"pid\":") else { return nil }
        let sidStart = sidRange.upperBound
        guard let sidEnd = line[sidStart...].firstIndex(of: "\"") else { return nil }
        let digits = line[pidRange.upperBound...].prefix(while: { $0.isNumber })
        guard let pid = Int32(digits) else { return nil }
        return (pid, String(line[sidStart..<sidEnd]))
    }
}

extension GrokLog {
    /// Model and effort from `[models]` in `~/.grok/config.toml`. `/model`
    /// saves the default there, so this follows switches made in Grok too.
    static func currentModel() -> (model: String?, effort: String?, fast: Bool?) {
        let url = home.appendingPathComponent(".grok/config.toml")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return (nil, nil, nil) }
        var inModels = false
        var model: String?
        var effort: String?
        var fast: Bool?
        for raw in text.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") { inModels = line == "[models]"; continue }
            guard inModels, let eq = line.firstIndex(of: "=") else { continue }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            if key == "default" {
                model = value.components(separatedBy: "[").first
                if value.contains("fast=true") { fast = true } else if value.contains("fast=false") { fast = false }
            }
            if key == "default_reasoning_effort" { effort = value }
        }
        return (model, effort, fast)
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
            let variants = (m["variants"] as? [[String: Any]]) ?? []
            let fast = variants.contains { ($0["variantStringRepresentation"] as? String)?.contains("fast=true") == true }
            return AgentModels.Option(id: id, name: name, supportsFast: fast)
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
        var supportsFast = false
    }
    var model: String?
    var effort: String?
    /// Grok's faster serving tier, when the model offers one.
    var fast: Bool?
    var models: [Option]
    var efforts: [String]

    var modelName: String {
        guard let model else { return "Model" }
        return models.first(where: { $0.id == model })?.name ?? model
    }
    var effortName: String {
        let base = effort.map { "\($0) effort" } ?? "Effort"
        return fast == true ? base + " · fast" : base
    }

    var modelSupportsFast: Bool {
        models.first(where: { $0.id == model })?.supportsFast ?? false
    }

    /// Re-read only when config.toml or the model cache changes on disk.
    private static var cached: (stamp: [Date?], value: AgentModels)?
    private static let lock = NSLock()

    static func grok() -> AgentModels {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let stamp = [".grok/config.toml", ".grok/agent-host/models_cache.json"].map {
            (try? FileManager.default.attributesOfItem(atPath: home.appendingPathComponent($0).path))?[.modificationDate] as? Date
        }
        lock.lock()
        defer { lock.unlock() }
        if let cached, cached.stamp == stamp { return cached.value }
        let now = GrokLog.currentModel()
        let value = AgentModels(model: now.model, effort: now.effort, fast: now.fast,
                                models: GrokLog.models(), efforts: ["low", "medium", "high", "xhigh"])
        cached = (stamp, value)
        return value
    }
}
