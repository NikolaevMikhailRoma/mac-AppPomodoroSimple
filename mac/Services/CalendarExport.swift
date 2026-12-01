import Foundation
import Observation
import PomodoroConfig
import PomodoroCore

/// Experimental: each finished work interval becomes an event in the user's
/// primary Google Calendar, in the day's next hour from 12:00 (config.json),
/// through the Calendar API. The settings are saved; the last result lives in memory.
@MainActor
@Observable
final class CalendarExport {
    enum Status: Equatable {
        case idle, sending
        case added(DateInterval)
        case failed(String)
    }

    private static let settingsKey = "CalendarExport"

    var settings: CalendarExportSettings {
        didSet { defaults.set(try? JSONEncoder().encode(settings), forKey: Self.settingsKey) }
    }
    private(set) var status = Status.idle
    /// The browser's Google sign-in is open.
    private(set) var connecting = false
    var connected: Bool { auth.connected }
    var firstEventHour: Int { config.firstEventHour }

    @ObservationIgnored private let config: GoogleCalendarConfig
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let auth: GoogleAuth
    @ObservationIgnored private var signIn: Task<Void, Never>?

    init(config: GoogleCalendarConfig, defaults: UserDefaults) {
        self.config = config
        self.defaults = defaults
        auth = GoogleAuth(config: config, defaults: defaults)
        settings = defaults.data(forKey: Self.settingsKey)
            .flatMap { try? JSONDecoder().decode(CalendarExportSettings.self, from: $0) }
            ?? CalendarExportSettings(enabled: false, title: config.title, color: config.color)
    }

    func connect() {
        connecting = true
        status = .idle
        signIn = Task {
            do {
                try await auth.connect()
            } catch is CancellationError {
            } catch {
                status = .failed(Self.text(error))
            }
            connecting = false
        }
    }

    func cancelConnect() {
        signIn?.cancel()
    }

    func disconnect() async {
        do {
            try await auth.disconnect()
            status = .idle
        } catch {
            status = .failed(Self.text(error))
        }
    }

    /// `number`: the day's count with this interval, from 1.
    func workFinished(number: Int) {
        guard settings.enabled else { return }
        Task { await send(slot(number)) }
    }

    /// A real event, in the slot of the day's `number`-th work interval.
    func sendTest(number: Int) async {
        await send(slot(number))
    }

    private func slot(_ number: Int) -> DateInterval {
        GoogleCalendar.slot(number: number, day: Date(), firstHour: config.firstEventHour,
                            minutes: config.eventMinutes, calendar: .current)
    }

    private func send(_ interval: DateInterval) async {
        let title = settings.title.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else {
            status = .failed("The event title is empty")
            return
        }
        status = .sending
        do {
            _ = try await create(interval, title: title, renew: false)
            status = .added(interval)
        } catch {
            status = .failed(Self.text(error))
        }
    }

    /// A 401 means the access token ended early: one more try with a new one.
    private func create(_ interval: DateInterval, title: String, renew: Bool) async throws -> String {
        let token = try await auth.accessToken(renew: renew)
        let request = GoogleCalendar.eventRequest(accessToken: token, title: title, interval: interval,
                                                  color: settings.color, timeZone: .current)
        let (data, status) = try await auth.send(request)
        if status == 401, !renew { return try await create(interval, title: title, renew: true) }
        return try GoogleCalendar.eventId(from: data, status: status).get()
    }

    private static func text(_ error: Error) -> String {
        (error as? GoogleCalendar.Failure)?.text ?? error.localizedDescription
    }
}
