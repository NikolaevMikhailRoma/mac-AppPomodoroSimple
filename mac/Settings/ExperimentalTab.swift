import SwiftUI
import PomodoroCore
import PomodoroConfig
import PomodoroUI

/// Finished work intervals as Google Calendar events, through the Calendar API.
struct ExperimentalTab: View {
    @Bindable var export: CalendarExport
    let timer: PomodoroTimer
    let metrics: SettingsWindowConfig

    var body: some View {
        VStack(spacing: 0) {
            ToggleRow("Add work intervals to Google Calendar", isOn: $export.settings.enabled, metrics: metrics)
            FormRow("Google account", metrics: metrics) {
                if export.connecting {
                    Hint("Waiting for the browser…", metrics: metrics)
                    Button("Cancel") { export.cancelConnect() }
                } else if let account = export.account {
                    Hint(account, metrics: metrics)
                    Button("Disconnect") { Task { await export.disconnect() } }
                } else {
                    Button("Connect…") { export.connect() }
                }
            }
            FormRow("Event title", metrics: metrics) {
                TextField("", text: $export.settings.title)
                    .labelsHidden()
                    .frame(width: metrics.textFieldWidth)
            }
            FormRow("Color", metrics: metrics) {
                Picker("", selection: $export.settings.color) {
                    ForEach(CalendarColor.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .frame(width: metrics.controlWidth)
            }
            HintRow(statusText, button: "Send Test Event", metrics: metrics) {
                // Where the next work interval will go.
                Task { await export.sendTest(number: timer.state.completedToday + 1) }
            }
            .disabled(export.status == .sending || export.connecting || export.account == nil)

            Hint("Each work interval of the day takes the next hour in your primary calendar, from \(export.firstEventHour):00. "
                 + "On connecting, Google says the app isn't verified: choose Advanced → Go to Pomodoro.", metrics: metrics)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, metrics.sectionTopPadding)
        }
    }

    private var statusText: String {
        switch export.status {
        case .idle: "Nothing sent yet"
        case .sending: "Sending…"
        case .added(let worked): "Added \(worked.start.formatted(date: .omitted, time: .shortened))–\(worked.end.formatted(date: .omitted, time: .shortened))"
        case .failed(let message): message
        }
    }
}
