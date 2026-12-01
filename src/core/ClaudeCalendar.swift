import Foundation

/// Google Calendar's event colours; `colorId` is the number the API takes.
public enum CalendarColor: String, CaseIterable, Codable, Sendable {
    case lavender, sage, grape, flamingo, banana, tangerine, peacock, graphite, blueberry, basil, tomato

    public var colorId: String { String(Self.allCases.firstIndex(of: self)! + 1) }
    public var title: String { rawValue.capitalized }
}

/// The Mac's experimental tab: whether finished work goes to Google Calendar, under what title and colour.
public struct CalendarExportSettings: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var title: String
    public var color: CalendarColor

    public init(enabled: Bool, title: String, color: CalendarColor) {
        self.enabled = enabled
        self.title = title
        self.color = color
    }
}

/// One `claude -p` run that creates a Google Calendar event through Claude's
/// connector: the prompt, and how to read the JSON it prints.
public enum ClaudeCalendar {
    public enum Outcome: Equatable, Sendable {
        case created(eventId: String)
        case failed(String)
    }

    public struct Reply: Equatable, Sendable {
        public var outcome: Outcome
        /// When Claude's sign-in ends; after that nothing gets through until `claude auth login`.
        public var signInEnds: Date?

        public init(outcome: Outcome, signInEnds: Date?) {
            self.outcome = outcome
            self.signInEnds = signInEnds
        }
    }

    /// Longest piece of claude's own text shown as an error.
    private static let messageLimit = 200

    /// The times come from the timer, so the model only passes them on.
    /// Usage: `ClaudeCalendar.createPrompt(title: "Pomodoro", interval: worked, color: .sage, timeZone: .current)`
    public static func createPrompt(title: String, interval: DateInterval, color: CalendarColor, timeZone: TimeZone) -> String {
        let format = ISO8601DateFormatter()
        format.timeZone = timeZone
        format.formatOptions = [.withInternetDateTime]
        // JSON quoting: a quote in the title cannot end it early.
        let quoted = String(decoding: try! JSONEncoder().encode(title), as: UTF8.self)
        return "Create one event in my primary Google Calendar. Title: \(quoted). "
            + "Start: \(format.string(from: interval.start)). End: \(format.string(from: interval.end)). "
            + "colorId: \(color.colorId). Do not read, modify or delete any other events. "
            + "Reply with the created event's ID only, nothing else."
    }

    /// The day's `number`-th work interval (from 1) takes the `number`-th of back-to-back `minutes`-long slots from `firstHour`:00.
    /// Usage: `ClaudeCalendar.slot(number: 3, day: Date(), firstHour: 12, minutes: 60, calendar: .current)` is 14:00–15:00 today
    public static func slot(number: Int, day: Date, firstHour: Int, minutes: Int, calendar: Calendar) -> DateInterval {
        let first = calendar.date(bySettingHour: firstHour, minute: 0, second: 0, of: day)!
        let start = calendar.date(byAdding: .minute, value: (number - 1) * minutes, to: first)!
        return DateInterval(start: start, duration: TimeInterval(minutes * 60))
    }

    /// `output` is what `claude -p --output-format json` printed; `errors`, its stderr.
    public static func parse(output: Data, errors: Data) -> Reply {
        guard let json = (try? JSONSerialization.jsonObject(with: output)) as? [String: Any] else {
            let text = [output, errors].map(trimmed).first { !$0.isEmpty }
            return Reply(outcome: .failed(text.map(short) ?? "claude printed nothing"), signInEnds: nil)
        }
        let ends = (json["credential_expires_at"] as? String).flatMap(date)
        let result = trimmed(json["result"] as? String ?? "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "`"))
        guard json["is_error"] as? Bool == false, json["subtype"] as? String == "success" else {
            return Reply(outcome: .failed(result.isEmpty ? "claude failed" : short(result)), signInEnds: ends)
        }
        guard result.range(of: "^[A-Za-z0-9_]{5,}$", options: .regularExpression) != nil else {
            return Reply(outcome: .failed("Unexpected reply: \(short(result))"), signInEnds: ends)
        }
        return Reply(outcome: .created(eventId: result), signInEnds: ends)
    }

    private static func trimmed(_ data: Data) -> String {
        trimmed(String(decoding: data, as: UTF8.self))
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func short(_ text: String) -> String {
        text.count > messageLimit ? String(text.prefix(messageLimit)) + "…" : text
    }

    private static func date(_ text: String) -> Date? {
        let format = ISO8601DateFormatter()
        format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return format.date(from: text)
    }
}
