import AppKit
import Network
import Observation
import PomodoroConfig
import PomodoroCore
import Security

/// Google sign-in for the calendar export: the browser, a one-off listener on
/// 127.0.0.1 for its return, and the refresh token in the login Keychain.
/// Whether an account is connected is in the defaults, so the settings show it
/// without reading the Keychain.
@MainActor
@Observable
final class GoogleAuth {
    private static let connectedKey = "GoogleConnected"

    private(set) var connected: Bool

    @ObservationIgnored private let config: GoogleCalendarConfig
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let session: URLSession
    /// Read from the Keychain once a launch: each read may ask for the login password.
    @ObservationIgnored private var refreshToken: String?
    @ObservationIgnored private var access: (token: String, expiresAt: Date)?

    init(config: GoogleCalendarConfig, defaults: UserDefaults) {
        self.config = config
        self.defaults = defaults
        connected = defaults.bool(forKey: Self.connectedKey)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = config.requestTimeoutSeconds
        session = URLSession(configuration: configuration)
    }

    /// Opens Google's sign-in in the browser and waits for it to come back. Cancelling the task stops the wait.
    func connect() async throws {
        let client = try Self.client()
        let verifier = GoogleCalendar.randomToken()
        let state = GoogleCalendar.randomToken()
        let loopback = try Loopback()
        defer { loopback.stop() }
        let redirect = URL(string: "http://127.0.0.1:\(try await loopback.start())")!
        NSWorkspace.shared.open(GoogleCalendar.signInURL(client: client, redirect: redirect, scopes: config.scopes,
                                                         verifier: verifier, state: state))
        let target = try await loopback.firstRequest(timeout: config.signInTimeoutSeconds)
        let code = try GoogleCalendar.code(fromRedirect: target, state: state).get()
        let tokens = try await fetchTokens(GoogleCalendar.codeRequest(client: client, code: code, verifier: verifier, redirect: redirect))
        guard Set(config.scopes).isSubset(of: tokens.scopes) else {
            throw GoogleCalendar.Failure.message("Google gave no access to the calendar: connect again and tick it")
        }
        guard let refresh = tokens.refreshToken else { throw GoogleCalendar.Failure.message("Google sent no refresh token") }
        guard Keychain.save(refresh) else { throw GoogleCalendar.Failure.message("The Keychain refused to keep the Google sign-in") }
        refreshToken = refresh
        access = (tokens.accessToken, tokens.expiresAt)
        connected = true
        defaults.set(true, forKey: Self.connectedKey)
    }

    /// Revokes the app's access at Google and forgets it here; the sign-in is gone from this Mac even when Google fails.
    func disconnect() async throws {
        // A refused Keychain must not leave the account stuck as connected.
        let token = try? await storedRefreshToken()
        forget()
        guard let token else {
            throw GoogleCalendar.Failure.message("Disconnected here; Google keeps the access until you remove Pomodoro at myaccount.google.com/permissions")
        }
        let (_, status) = try await send(GoogleCalendar.revokeRequest(token: token))
        guard status == 200 else {
            throw GoogleCalendar.Failure.message("Google did not revoke access (\(status)): remove Pomodoro at myaccount.google.com/permissions")
        }
    }

    /// The access token in memory while it lasts, otherwise a new one; `renew` skips the one in memory.
    func accessToken(renew: Bool) async throws -> String {
        if !renew, let access, access.expiresAt > Date().addingTimeInterval(60) { return access.token }
        let client = try Self.client()
        let refresh = try await storedRefreshToken()
        do {
            let tokens = try await fetchTokens(GoogleCalendar.refreshRequest(client: client, refreshToken: refresh))
            access = (tokens.accessToken, tokens.expiresAt)
            return tokens.accessToken
        } catch GoogleCalendar.Failure.signInExpired {
            forget()
            throw GoogleCalendar.Failure.signInExpired
        }
    }

    /// The status is the caller's to read: a 401 from the Calendar API means a new access token.
    func send(_ request: URLRequest) async throws -> (Data, Int) {
        do {
            let (data, response) = try await session.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch {
            throw GoogleCalendar.Failure.message(error.localizedDescription)
        }
    }

    private func fetchTokens(_ request: URLRequest) async throws -> GoogleCalendar.Tokens {
        let (data, status) = try await send(request)
        return try GoogleCalendar.tokens(from: data, status: status, now: Date()).get()
    }

    private func storedRefreshToken() async throws -> String {
        guard connected else { throw GoogleCalendar.Failure.message("Connect a Google account first") }
        if let refreshToken { return refreshToken }
        // Off the main thread: the Keychain may ask for the login password.
        guard let token = await Task.detached(operation: { Keychain.read() }).value else {
            throw GoogleCalendar.Failure.message("No Google sign-in in the Keychain: connect again")
        }
        refreshToken = token
        return token
    }

    private func forget() {
        Keychain.delete()
        refreshToken = nil
        access = nil
        connected = false
        defaults.removeObject(forKey: Self.connectedKey)
    }

    /// `build.sh` puts it in Contents/Resources from the gitignored mac/Resources/google-client.json.
    private static func client() throws -> GoogleCalendar.Client {
        guard let url = Bundle.main.url(forResource: "google-client", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let client = try? JSONDecoder().decode(GoogleCalendar.Client.self, from: data) else {
            throw GoogleCalendar.Failure.message("No Google client in the app: build it with mac/Resources/google-client.json")
        }
        return client
    }
}

/// The refresh token: one generic password in the login Keychain.
private enum Keychain {
    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.nikolaev.pomodoro.google",
            kSecAttrAccount as String: "refresh-token",
        ]
    }

    /// Nil when there is none, or the user denied the Keychain's prompt.
    static func read() -> String? {
        var item: CFTypeRef?
        var search = query
        search[kSecReturnData as String] = true
        search[kSecMatchLimit as String] = kSecMatchLimitOne
        guard SecItemCopyMatching(search as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    static func save(_ token: String) -> Bool {
        delete()
        var item = query
        item[kSecAttrLabel as String] = "Pomodoro: Google Calendar"
        item[kSecValueData as String] = Data(token.utf8)
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func delete() {
        SecItemDelete(query as CFDictionary)
    }
}

/// Listens on 127.0.0.1 for the browser's return from Google's sign-in.
/// Every mutable field is touched only on `queue`.
private final class Loopback: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "com.nikolaev.pomodoro.google-sign-in")
    private var waiting: CheckedContinuation<String, Error>?
    /// What came before anyone waited: the browser's request, a timeout or a cancel.
    private var early: Result<String, Error>?
    private var done = false

    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: parameters)
    }

    /// The port it listens on.
    func start() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { (started: CheckedContinuation<UInt16, Error>) in
            listener.stateUpdateHandler = { [listener] state in
                switch state {
                case .ready:
                    listener.stateUpdateHandler = nil
                    started.resume(returning: listener.port!.rawValue)
                case .failed(let error):
                    listener.stateUpdateHandler = nil
                    started.resume(throwing: error)
                case .cancelled:
                    listener.stateUpdateHandler = nil
                    started.resume(throwing: CancellationError())
                default: break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in self?.receive(connection) }
            listener.start(queue: queue)
        }
    }

    /// The first request's path and query, "/?code=…&state=…".
    func firstRequest(timeout: TimeInterval) async throws -> String {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (waiting: CheckedContinuation<String, Error>) in
                queue.async {
                    self.waiting = waiting
                    if let early = self.early { self.finish(early) }
                }
                queue.asyncAfter(deadline: .now() + timeout) {
                    self.finish(.failure(GoogleCalendar.Failure.message("The browser sign-in did not finish in \(Int(timeout / 60)) min")))
                }
            }
        } onCancel: {
            queue.async { self.finish(.failure(CancellationError())) }
        }
    }

    func stop() {
        listener.cancel()
    }

    private func receive(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [self] data, _, _, _ in
            // "GET /?code=… HTTP/1.1"
            let line = data.map { String(decoding: $0, as: UTF8.self) }?.components(separatedBy: "\r\n").first ?? ""
            let parts = line.split(separator: " ")
            let page = "<p style=\"font: 16px -apple-system\">Pomodoro got Google's answer. You can close this tab.</p>"
            let response = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(page.utf8.count)\r\n"
                + "Connection: close\r\n\r\n" + page
            connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
            // Not the favicon and the like.
            guard parts.count >= 2, parts[1].contains("code=") || parts[1].contains("error=") else { return }
            finish(.success(String(parts[1])))
        }
    }

    private func finish(_ result: Result<String, Error>) {
        guard !done else { return }
        guard let waiting else {
            if early == nil { early = result }
            return
        }
        done = true
        self.waiting = nil
        waiting.resume(with: result)
    }
}
