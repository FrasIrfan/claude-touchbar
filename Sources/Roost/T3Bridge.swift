import Foundation
import SQLite3

/// Reads what T3 Code already knows: which agent thread was used last, which
/// one is waiting on the user, and the plan-usage snapshot T3 stores after
/// calling the provider's usage endpoint. The Touch Bar never talks to the
/// network itself.
enum T3Bridge {
    struct Snapshot {
        var focused: AgentKind = .claude
        var asking: AgentKind?
        /// Provider of the focused user thread when its latest turn status is
        /// `running`. That column is T3's own record of a live turn; the
        /// stream-json Claude process does not keep our hooks in "thinking".
        var working: AgentKind?
        /// `started_at` of that running turn, so the timer counts from T3's start.
        var workingSince: Date?
        /// Title of the thread in front, and its running subagents.
        var title: String?
        var subagents = 0
        /// The project the thread in front belongs to.
        var project: String?
        var usage: [AgentKind: PlanUsage] = [:]
    }

    private static var home: URL {
        FileManager.default.homeDirectoryForCurrentUser
    }

    private static var lastStamp: [TimeInterval] = []
    private static var lastSnapshot: Snapshot?

    /// The database and its write-ahead log: when neither changed, nothing in
    /// T3 changed, and the last answer still holds.
    private static func stamp() -> [TimeInterval] {
        let base = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".t3/userdata/statev2.sqlite").path
        return [base, base + "-wal"].flatMap { path -> [TimeInterval] in
            var st = stat()
            guard stat(path, &st) == 0 else { return [0, 0] }
            return [TimeInterval(st.st_mtimespec.tv_sec) + TimeInterval(st.st_mtimespec.tv_nsec) / 1e9, TimeInterval(st.st_size)]
        }
    }

    static func snapshot() -> Snapshot {
        // A running turn's timer needs no re-read; its start time is stored.
        let now = stamp()
        var snap: Snapshot
        if now == lastStamp, let cached = lastSnapshot {
            snap = cached
        } else {
            snap = readSnapshot()
            lastStamp = now
            lastSnapshot = snap
        }
        // Usage lives in its own files (each read is cached by date).
        var usage: [AgentKind: PlanUsage] = [:]
        for agent in [AgentKind.claude, .codex, .grok, .cursor, .opencode] {
            if let plan = readUsage(for: agent) { usage[agent] = plan }
        }
        snap.usage = usage
        return snap
    }

    private static func readSnapshot() -> Snapshot {
        var snap = Snapshot()
        snap.focused = focusedProvider()
        snap.asking = askingProvider()
        snap.title = focusedTitle()
        snap.project = query("""
        SELECT p.title FROM projection_projects p JOIN orchestration_v2_projection_threads t
          ON t.project_id = p.project_id WHERE t.thread_id = (\(focusedThreadSQL));
        """)
        snap.subagents = Int(query("""
        SELECT count(*) FROM orchestration_v2_projection_subagents
        WHERE thread_id = (\(focusedThreadSQL)) AND status = 'running';
        """) ?? "") ?? 0
        if let started = focusedRunningTurnStart() {
            snap.working = snap.focused
            snap.workingSince = started
        }
        var usage: [AgentKind: PlanUsage] = [:]
        for agent in [AgentKind.claude, .grok, .codex, .cursor, .opencode] {
            if let plan = readUsage(for: agent) { usage[agent] = plan }
        }
        snap.usage = usage
        return snap
    }

    /// The provider of the newest user thread. Subagent threads are skipped
    /// so a background helper doesn't steal the icon from the thread in front.
    private static func focusedProvider() -> AgentKind {
        let sql = """
        SELECT provider_instance_id
        FROM orchestration_v2_projection_threads
        WHERE archived_at IS NULL AND deleted_at IS NULL
          AND provider_instance_id IS NOT NULL
          AND thread_id NOT LIKE 'thread:subagent:%'
        ORDER BY updated_at DESC
        LIMIT 1;
        """
        guard let id = query(sql) else { return .claude }
        return AgentKind.fromProvider(id)
    }

    private static let focusedThreadSQL = """
        SELECT thread_id FROM orchestration_v2_projection_threads
        WHERE archived_at IS NULL AND deleted_at IS NULL
          AND provider_instance_id IS NOT NULL
          AND thread_id NOT LIKE 'thread:subagent:%'
        ORDER BY updated_at DESC LIMIT 1
        """

    private static func focusedTitle() -> String? {
        query("SELECT title FROM orchestration_v2_projection_threads WHERE thread_id = (\(focusedThreadSQL));")
    }

    /// A T3 thread waiting on the user: an unanswered question (user_input)
    /// or a command waiting for approval (command).
    private static func askingProvider() -> AgentKind? {
        let sql = """
        SELECT t.provider_instance_id
        FROM orchestration_v2_projection_runtime_requests r
        JOIN orchestration_v2_projection_threads t ON t.thread_id = r.thread_id
        WHERE r.kind IN ('user_input', 'command')
          AND r.status NOT IN ('resolved', 'completed', 'cancelled', 'canceled', 'failed')
          AND t.provider_instance_id IS NOT NULL
        ORDER BY r.created_at DESC
        LIMIT 1;
        """
        guard let id = query(sql) else { return nil }
        return AgentKind.fromProvider(id)
    }

    /// True when the focused user thread has a provider turn with status
    /// `running`. Other statuses seen in this database: completed, failed,
    /// interrupted.
    private static func focusedRunningTurnStart() -> Date? {
        let sql = """
        SELECT u.started_at
        FROM orchestration_v2_projection_provider_turns u
        WHERE u.thread_id = (
            SELECT thread_id
            FROM orchestration_v2_projection_threads
            WHERE archived_at IS NULL AND deleted_at IS NULL
              AND provider_instance_id IS NOT NULL
              AND thread_id NOT LIKE 'thread:subagent:%'
            ORDER BY updated_at DESC
            LIMIT 1
        )
          AND u.status = 'running'
        ORDER BY u.started_at DESC
        LIMIT 1;
        """
        guard let raw = query(sql) else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: raw) { return date }
        iso.formatOptions = [.withInternetDateTime]
        // A running turn whose time we can't read still counts as running.
        return iso.date(from: raw) ?? Date()
    }

    private static var usageCache: [String: (stamp: Date?, plan: PlanUsage?)] = [:]

    private static func readUsage(for agent: AgentKind) -> PlanUsage? {
        guard let name = agent.cacheFileName else { return nil }
        let url = home.appendingPathComponent(".t3/caches/\(name)")
        let stamp = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        if let hit = usageCache[name], hit.stamp == stamp { return hit.plan }
        let plan = parseUsage(url)
        usageCache[name] = (stamp, plan)
        return plan
    }

    private static func parseUsage(_ url: URL) -> PlanUsage? {
        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let limits = root["usageLimits"] as? [String: Any],
              let windows = limits["windows"] as? [[String: Any]] else { return nil }
        return PlanUsage(t3Windows: windows)
    }

    /// One read-only connection, kept open. Launching `sqlite3` for each of
    /// the three queries cost about 50 ms every poll. Used from the poll's
    /// background queue only, one call at a time.
    private static var db: OpaquePointer?
    private static let lock = NSLock()

    private static func query(_ sql: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        if db == nil {
            let path = home.appendingPathComponent(".t3/userdata/statev2.sqlite").path
            guard FileManager.default.fileExists(atPath: path) else { return nil }
            var handle: OpaquePointer?
            guard sqlite3_open_v2(path, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else {
                sqlite3_close(handle)
                return nil
            }
            sqlite3_busy_timeout(handle, 200)   // T3 writes while we read (WAL)
            db = handle
        }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            sqlite3_finalize(stmt)
            // A broken handle (file replaced): reopen on the next call.
            sqlite3_close(db)
            db = nil
            return nil
        }
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_ROW, let text = sqlite3_column_text(stmt, 0) else { return nil }
        let value = String(cString: text).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
