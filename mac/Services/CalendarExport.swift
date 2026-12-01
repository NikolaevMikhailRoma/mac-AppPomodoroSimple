import Foundation
import Observation
import PomodoroConfig
import PomodoroCore

/// Experimental: each finished work interval becomes a Google Calendar event
/// in the day's next hour from 12:00 (config.json), written by Claude Code
/// (`claude -p`) through its Google Calendar connector.
/// Only the settings are saved; the last result lives in memory, and claude
/// keeps no session on disk.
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
    private(set) var signInEnds: Date?

    @ObservationIgnored private let config: ClaudeCalendarConfig
    @ObservationIgnored private let defaults: UserDefaults

    init(config: ClaudeCalendarConfig, defaults: UserDefaults) {
        self.config = config
        self.defaults = defaults
        settings = defaults.data(forKey: Self.settingsKey)
            .flatMap { try? JSONDecoder().decode(CalendarExportSettings.self, from: $0) }
            ?? CalendarExportSettings(enabled: false, title: config.title, color: config.color)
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
        ClaudeCalendar.slot(number: number, day: Date(), firstHour: config.firstEventHour,
                            minutes: config.eventMinutes, calendar: .current)
    }

    private func send(_ worked: DateInterval) async {
        let title = settings.title.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else {
            status = .failed("The event title is empty")
            return
        }
        status = .sending
        let prompt = ClaudeCalendar.createPrompt(title: title, interval: worked, color: settings.color, timeZone: .current)
        let config = config
        let reply = await Task.detached { Self.run(prompt, config) }.value
        if let ends = reply.signInEnds { signInEnds = ends }
        switch reply.outcome {
        case .created: status = .added(worked)
        case .failed(let message): status = .failed(message)
        }
    }

    /// Blocks until claude exits; a run past the timeout is stopped.
    private nonisolated static func run(_ prompt: String, _ config: ClaudeCalendarConfig) -> ClaudeCalendar.Reply {
        let path = (config.claudePath as NSString).expandingTildeInPath
        guard FileManager.default.isExecutableFile(atPath: path) else {
            return ClaudeCalendar.Reply(outcome: .failed("No claude at \(config.claudePath)"), signInEnds: nil)
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["-p", prompt, "--allowedTools", config.allowedTools, "--model", config.model,
                             "--output-format", "json", "--no-session-persistence"]
        // No project folder: no CLAUDE.md or project settings to steer the run.
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        // claude -p reads a piped stdin as part of the prompt; this one is empty.
        process.standardInput = FileHandle.nullDevice
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        do {
            try process.run()
        } catch {
            return ClaudeCalendar.Reply(outcome: .failed("Could not start claude: \(error.localizedDescription)"), signInEnds: nil)
        }
        let timeout = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + config.timeoutSeconds, execute: timeout)
        let out = output.fileHandleForReading.readDataToEndOfFile()
        let err = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timeout.cancel()
        if process.terminationReason == .uncaughtSignal {
            return ClaudeCalendar.Reply(outcome: .failed("claude did not finish in \(Int(config.timeoutSeconds)) s"), signInEnds: nil)
        }
        return ClaudeCalendar.parse(output: out, errors: err)
    }
}
