import Foundation
import PomodoroCore

/// The Mac's experimental Google Calendar export through Claude Code (`claude -p`).
public struct ClaudeCalendarConfig: Codable, Equatable, Sendable {
    /// `~` is the user's home. An app opened from Finder has no shell PATH, so the full path.
    public var claudePath = "~/.local/bin/claude"
    public var model = "haiku"
    /// The connector's MCP server: the only tools the run may use.
    public var allowedTools = "mcp__claude_ai_Google_Calendar"
    /// A run still going after this is stopped.
    public var timeoutSeconds = 120.0
    /// The first launch's title and colour, until the user changes them.
    public var title = "Pomodoro"
    public var color = CalendarColor.sage
    /// The day's work intervals go back to back from this hour, one `eventMinutes` slot each.
    public var firstEventHour = 12
    public var eventMinutes = 60

    public init() {}
}
