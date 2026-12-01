import Foundation
import PomodoroCore

/// The Mac's experimental Google Calendar export. The app's OAuth client is not
/// here: it is the gitignored `mac/Resources/google-client.json` (docs/DEBUG.md).
public struct GoogleCalendarConfig: Codable, Equatable, Sendable {
    /// Events in the calendars the user owns: Google has nothing narrower that reaches the primary calendar.
    public var scopes = ["https://www.googleapis.com/auth/calendar.events.owned"]
    /// A request to Google still going after this fails.
    public var requestTimeoutSeconds = 30.0
    /// The app stops waiting for the browser's sign-in after this.
    public var signInTimeoutSeconds = 300.0
    /// The first launch's title and colour, until the user changes them.
    public var title = "Pomodoro"
    public var color = CalendarColor.sage
    /// The day's work intervals go back to back from this hour, one `eventMinutes` slot each.
    public var firstEventHour = 12
    public var eventMinutes = 60

    public init() {}
}
