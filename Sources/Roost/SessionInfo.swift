import Foundation

/// Follows the active session's transcript (the JSONL file Claude Code writes)
/// to learn which model and effort level its latest reply used.
final class SessionInfo {
    var model: String?
    var effort: String?

    var onUpdate: (() -> Void)?

    private var transcriptURL: URL?
    private var readOffset: UInt64 = 0
    private var timer: Timer?

    /// "claude-opus-5-5" → "Opus 5.5"
    static func displayName(_ model: String) -> String {
        var parts = (model.hasPrefix("claude-") ? String(model.dropFirst(7)) : model)
            .split(separator: "-").map(String.init)
        parts.removeAll { $0.count > 2 && $0.allSatisfy(\.isNumber) }  // drop date stamps
        guard let family = parts.first else { return model }
        let version = parts.dropFirst().joined(separator: ".")
        var text = family.prefix(1).uppercased() + family.dropFirst()
        if !version.isEmpty { text += " " + version }
        return text
    }

    var modelName: String { model.map(Self.displayName) ?? "Model" }
    var effortName: String { effort.map { "\($0) effort" } ?? "Effort" }

    func watch(transcriptPath: String) {
        let url = URL(fileURLWithPath: transcriptPath)
        // Same transcript? Keep our place instead of re-reading it all.
        if url != transcriptURL {
            transcriptURL = url
            readOffset = 0
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.poll()
        }
        poll()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func poll() {
        guard let url = transcriptURL,
              let handle = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? handle.close() }

        handle.seek(toFileOffset: readOffset)
        let data = handle.readDataToEndOfFile()
        readOffset += UInt64(data.count)
        guard !data.isEmpty else { return }

        var changed = false
        for line in data.split(separator: UInt8(ascii: "\n")) {
            guard let obj = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  obj["type"] as? String == "assistant",
                  let message = obj["message"] as? [String: Any] else { continue }
            if let m = message["model"] as? String, !m.hasPrefix("<") { model = m; changed = true }
            if let e = obj["effort"] as? String { effort = e; changed = true }
        }
        if changed {
            DispatchQueue.main.async { self.onUpdate?() }
        }
    }
}
