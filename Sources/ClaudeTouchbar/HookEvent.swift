import Foundation

/// One event forwarded from a Claude Code hook. Claude Code pipes JSON to
/// hook commands on stdin; our hook script relays that JSON to the app's
/// unix socket untouched, so the fields here mirror the official hook input.
/// See: https://docs.anthropic.com/en/docs/claude-code/hooks
struct HookEvent: Decodable {
    let hookEventName: String
    let sessionId: String?
    let transcriptPath: String?
    let cwd: String?
    /// Present on Notification events, e.g.
    /// "Claude needs your permission to use Bash".
    let message: String?
    /// Bundle id of the app the Claude session runs in, added by our relay.
    let touchbarHost: String?
    /// The tool being asked about, on PermissionRequest / tool events.
    let toolName: String?

    enum CodingKeys: String, CodingKey {
        case hookEventName = "hook_event_name"
        case sessionId = "session_id"
        case transcriptPath = "transcript_path"
        case cwd
        case message
        case touchbarHost = "touchbar_host"
        case toolName = "tool_name"
    }

    var isPermissionRequest: Bool {
        if hookEventName == "PermissionRequest" { return true }
        // Older Claude Code / fallback: the "needs your permission" notification.
        return hookEventName == "Notification" &&
            (message?.localizedCaseInsensitiveContains("permission") ?? false)
    }
}
