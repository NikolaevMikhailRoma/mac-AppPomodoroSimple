import CryptoKit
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

/// Google sign-in (OAuth for installed apps, with PKCE) and event creation as
/// plain requests and parsers; the Mac's `GoogleAuth` and `CalendarExport` send them.
public enum GoogleCalendar {
    /// The app's OAuth client in its Google Cloud project. A Desktop app client:
    /// Google does not treat its secret as one.
    public struct Client: Codable, Equatable, Sendable {
        public var clientId: String
        public var clientSecret: String

        public init(clientId: String, clientSecret: String) {
            self.clientId = clientId
            self.clientSecret = clientSecret
        }
    }

    public struct Tokens: Equatable, Sendable {
        public var accessToken: String
        public var expiresAt: Date
        /// Only from exchanging a sign-in code.
        public var refreshToken: String?
        /// From the ID token, with `email` among the scopes.
        public var email: String?
    }

    public enum Failure: Error, Equatable, Sendable {
        /// The refresh token stopped working: revoked, or unused for six months.
        case signInExpired
        case message(String)

        public var text: String {
            switch self {
            case .signInExpired: "Google access has ended: connect again"
            case .message(let text): text
            }
        }
    }

    private static let signInEndpoint = URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!
    private static let tokenEndpoint = URL(string: "https://oauth2.googleapis.com/token")!
    private static let revokeEndpoint = URL(string: "https://oauth2.googleapis.com/revoke")!
    private static let eventsEndpoint = URL(string: "https://www.googleapis.com/calendar/v3/calendars/primary/events")!
    /// Longest piece of Google's own text shown as an error.
    private static let messageLimit = 200

    /// 32 random bytes, base64url: a PKCE code verifier or a sign-in `state`.
    public static func randomToken() -> String {
        base64url(Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }))
    }

    /// PKCE S256 (RFC 7636): base64url of the verifier's SHA-256.
    public static func challenge(for verifier: String) -> String {
        base64url(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    /// The browser's sign-in page; Google sends the browser back to `redirect` with a code.
    /// Usage: `NSWorkspace.shared.open(GoogleCalendar.signInURL(client: c, redirect: r, scopes: s, verifier: v, state: st))`
    public static func signInURL(client: Client, redirect: URL, scopes: [String], verifier: String, state: String) -> URL {
        var components = URLComponents(url: signInEndpoint, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: client.clientId),
            URLQueryItem(name: "redirect_uri", value: redirect.absoluteString),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scopes.joined(separator: " ")),
            URLQueryItem(name: "code_challenge", value: challenge(for: verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "access_type", value: "offline"),
            // Google gives a refresh token only on the consent screen, so it is shown every time.
            URLQueryItem(name: "prompt", value: "select_account consent"),
        ]
        return components.url!
    }

    /// The sign-in code from the browser's return: `target` is the request's path and query, "/?code=…&state=…".
    public static func code(fromRedirect target: String, state: String) -> Result<String, Failure> {
        let items = URLComponents(string: target)?.queryItems ?? []
        let value = { (name: String) in items.first { $0.name == name }?.value }
        if let error = value("error") {
            return .failure(.message(error == "access_denied" ? "Access was not allowed in the browser" : "Google sign-in failed: \(error)"))
        }
        guard value("state") == state else { return .failure(.message("The browser's reply is not for this sign-in")) }
        guard let code = value("code"), !code.isEmpty else { return .failure(.message("Google sent no sign-in code")) }
        return .success(code)
    }

    public static func codeRequest(client: Client, code: String, verifier: String, redirect: URL) -> URLRequest {
        form(tokenEndpoint, [
            "client_id": client.clientId,
            "client_secret": client.clientSecret,
            "code": code,
            "code_verifier": verifier,
            "grant_type": "authorization_code",
            "redirect_uri": redirect.absoluteString,
        ])
    }

    public static func refreshRequest(client: Client, refreshToken: String) -> URLRequest {
        form(tokenEndpoint, [
            "client_id": client.clientId,
            "client_secret": client.clientSecret,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token",
        ])
    }

    public static func revokeRequest(token: String) -> URLRequest {
        form(revokeEndpoint, ["token": token])
    }

    /// The times come from the timer; `timeZone` writes them as the user's local time.
    public static func eventRequest(accessToken: String, title: String, interval: DateInterval, color: CalendarColor,
                                    timeZone: TimeZone) -> URLRequest {
        let format = ISO8601DateFormatter()
        format.timeZone = timeZone
        format.formatOptions = [.withInternetDateTime]
        let event: [String: Any] = [
            "summary": title,
            "start": ["dateTime": format.string(from: interval.start)],
            "end": ["dateTime": format.string(from: interval.end)],
            "colorId": color.colorId,
        ]
        var request = URLRequest(url: eventsEndpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try! JSONSerialization.data(withJSONObject: event, options: .sortedKeys)
        return request
    }

    /// The token endpoint's reply; `now` dates the access token's end.
    public static func tokens(from data: Data, status: Int, now: Date) -> Result<Tokens, Failure> {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard status == 200, let json, let access = json["access_token"] as? String,
              let lifetime = json["expires_in"] as? Double else {
            if json?["error"] as? String == "invalid_grant" { return .failure(.signInExpired) }
            return .failure(.message(problem(json, data: data, status: status)))
        }
        return .success(Tokens(accessToken: access, expiresAt: now.addingTimeInterval(lifetime),
                               refreshToken: json["refresh_token"] as? String,
                               email: (json["id_token"] as? String).flatMap(email(fromIDToken:))))
    }

    /// The created event's id, or Google's reason for refusing it.
    public static func eventId(from data: Data, status: Int) -> Result<String, Failure> {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if (200..<300).contains(status), let id = json?["id"] as? String { return .success(id) }
        return .failure(.message(problem(json, data: data, status: status)))
    }

    /// The day's `number`-th work interval (from 1) takes the `number`-th of back-to-back `minutes`-long slots from `firstHour`:00.
    /// Usage: `GoogleCalendar.slot(number: 3, day: Date(), firstHour: 12, minutes: 60, calendar: .current)` is 14:00–15:00 today
    public static func slot(number: Int, day: Date, firstHour: Int, minutes: Int, calendar: Calendar) -> DateInterval {
        let first = calendar.date(bySettingHour: firstHour, minute: 0, second: 0, of: day)!
        let start = calendar.date(byAdding: .minute, value: (number - 1) * minutes, to: first)!
        return DateInterval(start: start, duration: TimeInterval(minutes * 60))
    }

    /// Token errors carry `error_description`, Calendar API errors `error.message`.
    private static func problem(_ json: [String: Any]?, data: Data, status: Int) -> String {
        let text = (json?["error"] as? [String: Any])?["message"] as? String
            ?? json?["error_description"] as? String
            ?? json?["error"] as? String
            ?? String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "Google replied \(status)" }
        return "Google: " + (text.count > messageLimit ? String(text.prefix(messageLimit)) + "…" : text)
    }

    /// The token's signature is not checked: it came straight from Google over TLS, and only names the account in settings.
    private static func email(fromIDToken token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var text = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        text += String(repeating: "=", count: (4 - text.count % 4) % 4)
        guard let data = Data(base64Encoded: text),
              let claims = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        return claims["email"] as? String
    }

    private static func form(_ url: URL, _ fields: [String: String]) -> URLRequest {
        var components = URLComponents()
        components.queryItems = fields.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        // URLComponents leaves "+", which a form body reads as a space.
        request.httpBody = Data(components.percentEncodedQuery!.replacingOccurrences(of: "+", with: "%2B").utf8)
        return request
    }

    private static func base64url(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
