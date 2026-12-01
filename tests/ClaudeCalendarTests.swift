import Foundation
import Testing
@testable import PomodoroCore

@Suite("Google Calendar through claude -p")
struct ClaudeCalendarTests {
    private let start = Date(timeIntervalSince1970: 1_794_549_600) // 2026-11-13 06:00 UTC

    private func json(_ object: [String: Any]) -> Data {
        try! JSONSerialization.data(withJSONObject: object)
    }

    @Test("the prompt carries the timer's times in the local zone, the quoted title and the colour")
    func prompt() {
        let prompt = ClaudeCalendar.createPrompt(title: "Deep \"work\"", interval: DateInterval(start: start, duration: 1500),
                                                 color: .sage, timeZone: TimeZone(identifier: "Asia/Ho_Chi_Minh")!)
        #expect(prompt.contains("Start: 2026-11-13T13:00:00+07:00. End: 2026-11-13T13:25:00+07:00."))
        #expect(prompt.contains(#"Title: "Deep \"work\"""#))
        #expect(prompt.contains("colorId: 2."))
    }

    @Test("the day's n-th work interval takes the n-th hour from 12:00, whenever it ended")
    func slots() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        // `start` is 13:00 there.
        let first = ClaudeCalendar.slot(number: 1, day: start, firstHour: 12, minutes: 60, calendar: calendar)
        let third = ClaudeCalendar.slot(number: 3, day: start, firstHour: 12, minutes: 60, calendar: calendar)
        #expect(first == DateInterval(start: start.addingTimeInterval(-3600), duration: 3600))
        #expect(third == DateInterval(start: start.addingTimeInterval(3600), duration: 3600))
    }

    @Test("colour ids follow the API's numbering")
    func colorIds() {
        #expect(CalendarColor.lavender.colorId == "1")
        #expect(CalendarColor.basil.colorId == "10")
        #expect(CalendarColor.tomato.colorId == "11")
    }

    @Test("a success with an id is a created event, with the sign-in end")
    func created() {
        let reply = ClaudeCalendar.parse(output: json([
            "is_error": false, "subtype": "success", "result": "`aam1tv9ao0rs9m8aa0kr1vdlf8`\n",
            "credential_expires_at": "2026-11-18T03:05:50.762Z",
        ]), errors: Data())
        #expect(reply.outcome == .created(eventId: "aam1tv9ao0rs9m8aa0kr1vdlf8"))
        #expect(reply.signInEnds == Date(timeIntervalSince1970: 1_794_971_150.762))
    }

    @Test("an answer that is not an id fails, though claude called it a success")
    func notAnId() {
        let reply = ClaudeCalendar.parse(output: json([
            "is_error": false, "subtype": "success",
            "result": "I couldn't create the event. The Google Calendar connector isn't authorized.",
        ]), errors: Data())
        #expect(reply.outcome == .failed("Unexpected reply: I couldn't create the event. The Google Calendar connector isn't authorized."))
    }

    @Test("claude's own error is shown")
    func error() {
        let reply = ClaudeCalendar.parse(output: json(["is_error": true, "subtype": "error_during_execution", "result": "boom"]),
                                         errors: Data())
        #expect(reply.outcome == .failed("boom"))
    }

    @Test("no JSON: stderr says why")
    func noJSON() {
        let reply = ClaudeCalendar.parse(output: Data(), errors: Data("Not logged in\n".utf8))
        #expect(reply.outcome == .failed("Not logged in"))
        #expect(ClaudeCalendar.parse(output: Data(), errors: Data()).outcome == .failed("claude printed nothing"))
    }
}
