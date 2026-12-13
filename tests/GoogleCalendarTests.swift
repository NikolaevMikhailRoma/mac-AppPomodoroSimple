import Foundation
import Testing
@testable import PomodoroCore

@Suite("Google Calendar API")
struct GoogleCalendarTests {
    private let start = Date(timeIntervalSince1970: 1_794_549_600) // 2026-11-13 06:00 UTC
    private let client = GoogleCalendar.Client(clientId: "id.apps.googleusercontent.com", clientSecret: "GOCSPX-secret")
    private let redirect = URL(string: "http://127.0.0.1:50123")!

    private func json(_ object: [String: Any]) -> Data {
        try! JSONSerialization.data(withJSONObject: object)
    }

    private func items(_ url: URL?) -> [String: String] {
        let items = URLComponents(url: url!, resolvingAgainstBaseURL: false)!.queryItems!
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value!) })
    }

    private func formFields(_ request: URLRequest) -> [String: String] {
        items(URL(string: "x:?" + String(decoding: request.httpBody!, as: UTF8.self)))
    }

    @Test("the day's n-th work interval takes the n-th hour from 12:00, whenever it ended")
    func slots() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        // `start` is 13:00 there.
        let first = GoogleCalendar.slot(number: 1, day: start, firstHour: 12, minutes: 60, calendar: calendar)
        let third = GoogleCalendar.slot(number: 3, day: start, firstHour: 12, minutes: 60, calendar: calendar)
        #expect(first == DateInterval(start: start.addingTimeInterval(-3600), duration: 3600))
        #expect(third == DateInterval(start: start.addingTimeInterval(3600), duration: 3600))
    }

    @Test("PKCE challenge matches RFC 7636's example; random tokens are base64url and differ")
    func pkce() {
        #expect(GoogleCalendar.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
                == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        let token = GoogleCalendar.randomToken()
        #expect(token.count == 43)
        #expect(token.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil)
        #expect(token != GoogleCalendar.randomToken())
    }

    @Test("the sign-in page asks for a code to the loopback, with PKCE, the scopes and a refresh token")
    func signInURL() {
        let url = GoogleCalendar.signInURL(client: client, redirect: redirect, scopes: ["a", "b"],
                                           verifier: "verifier", state: "state")
        let query = items(url)
        #expect(url.absoluteString.hasPrefix("https://accounts.google.com/o/oauth2/v2/auth?"))
        #expect(query["client_id"] == client.clientId)
        #expect(query["redirect_uri"] == "http://127.0.0.1:50123")
        #expect(query["response_type"] == "code")
        #expect(query["scope"] == "a b")
        #expect(query["code_challenge"] == GoogleCalendar.challenge(for: "verifier"))
        #expect(query["code_challenge_method"] == "S256")
        #expect(query["state"] == "state")
        #expect(query["access_type"] == "offline")
    }

    @Test("the browser's return gives the code, or says why not")
    func redirectCode() {
        #expect(GoogleCalendar.code(fromRedirect: "/?state=s&code=4/0Ab&scope=email", state: "s") == .success("4/0Ab"))
        #expect(GoogleCalendar.code(fromRedirect: "/?state=other&code=4/0Ab", state: "s")
                == .failure(.message("The browser's reply is not for this sign-in")))
        #expect(GoogleCalendar.code(fromRedirect: "/?error=access_denied&state=s", state: "s")
                == .failure(.message("Access was not allowed in the browser")))
    }

    @Test("token requests are forms with the client, and a + in a value stays a +")
    func tokenRequests() {
        let exchange = GoogleCalendar.codeRequest(client: client, code: "4/0A+b", verifier: "v", redirect: redirect)
        #expect(exchange.url?.absoluteString == "https://oauth2.googleapis.com/token")
        #expect(exchange.httpMethod == "POST")
        #expect(String(decoding: exchange.httpBody!, as: UTF8.self).contains("code=4/0A%2Bb&"))
        #expect(formFields(exchange) == [
            "client_id": client.clientId, "client_secret": client.clientSecret, "code": "4/0A+b",
            "code_verifier": "v", "grant_type": "authorization_code", "redirect_uri": "http://127.0.0.1:50123",
        ])
        let refresh = GoogleCalendar.refreshRequest(client: client, refreshToken: "1//0g")
        #expect(formFields(refresh)["grant_type"] == "refresh_token")
        #expect(formFields(refresh)["refresh_token"] == "1//0g")
    }

    @Test("the event carries the timer's times in the local zone, the title and the colour")
    func eventRequest() throws {
        let request = GoogleCalendar.eventRequest(accessToken: "ya29", title: "Deep \"work\"",
                                                  interval: DateInterval(start: start, duration: 3600), color: .sage,
                                                  timeZone: TimeZone(identifier: "Asia/Ho_Chi_Minh")!)
        #expect(request.url?.absoluteString == "https://www.googleapis.com/calendar/v3/calendars/primary/events")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer ya29")
        let event = try #require(try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
        #expect(event["summary"] as? String == "Deep \"work\"")
        #expect((event["start"] as? [String: String])?["dateTime"] == "2026-11-13T13:00:00+07:00")
        #expect((event["end"] as? [String: String])?["dateTime"] == "2026-11-13T14:00:00+07:00")
        #expect(event["colorId"] as? String == "2")
        #expect(event["reminders"] as? [String: Bool] == ["useDefault": false])
    }

    @Test("colour ids follow the API's numbering")
    func colorIds() {
        #expect(CalendarColor.lavender.colorId == "1")
        #expect(CalendarColor.basil.colorId == "10")
        #expect(CalendarColor.tomato.colorId == "11")
    }

    @Test("a token reply gives the access token's end, the refresh token and the scopes the user allowed")
    func tokens() {
        let reply = GoogleCalendar.tokens(from: json([
            "access_token": "ya29", "expires_in": 3599, "refresh_token": "1//0g",
            "scope": "https://www.googleapis.com/auth/calendar.events.owned openid",
        ]), status: 200, now: start)
        #expect(reply == .success(GoogleCalendar.Tokens(
            accessToken: "ya29", expiresAt: start.addingTimeInterval(3599), refreshToken: "1//0g",
            scopes: ["https://www.googleapis.com/auth/calendar.events.owned", "openid"])))
        let unticked = GoogleCalendar.tokens(from: json(["access_token": "ya29", "expires_in": 3599, "scope": "openid"]),
                                             status: 200, now: start)
        #expect((try? unticked.get())?.scopes.contains("https://www.googleapis.com/auth/calendar.events.owned") == false)
    }

    @Test("a revoked refresh token ends the sign-in; other token errors are shown")
    func tokenErrors() {
        #expect(GoogleCalendar.tokens(from: json(["error": "invalid_grant", "error_description": "Token has been expired or revoked."]),
                                      status: 400, now: start) == .failure(.signInExpired))
        #expect(GoogleCalendar.tokens(from: json(["error": "invalid_client", "error_description": "Unauthorized"]),
                                      status: 401, now: start) == .failure(.message("Google: Unauthorized")))
        #expect(GoogleCalendar.tokens(from: Data(), status: 502, now: start) == .failure(.message("Google replied 502")))
    }

    @Test("a created event gives its id; an API error gives Google's message")
    func eventReply() {
        #expect(GoogleCalendar.eventId(from: json(["id": "aam1tv9ao0rs9m8aa0kr1vdlf8", "status": "confirmed"]), status: 200)
                == .success("aam1tv9ao0rs9m8aa0kr1vdlf8"))
        #expect(GoogleCalendar.eventId(from: json(["error": ["code": 403, "message": "Insufficient Permission"]]), status: 403)
                == .failure(.message("Google: Insufficient Permission")))
    }
}
