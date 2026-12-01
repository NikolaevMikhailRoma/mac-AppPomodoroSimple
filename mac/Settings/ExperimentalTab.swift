import SwiftUI
import PomodoroCore
import PomodoroConfig
import PomodoroUI

/// Finished work intervals as Google Calendar events, through Claude Code.
struct ExperimentalTab: View {
    @Bindable var export: CalendarExport
    let timer: PomodoroTimer
    let metrics: SettingsWindowConfig

    var body: some View {
        VStack(spacing: 0) {
            ToggleRow("Add work intervals to Google Calendar", isOn: $export.settings.enabled, metrics: metrics)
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
            .disabled(export.status == .sending)

            Hint("Runs Claude Code (claude -p) with its Google Calendar connector, which has to be connected in Claude. "
                 + "Nothing is kept: the result above is gone when the app quits.", metrics: metrics)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, metrics.sectionTopPadding)
        }
    }

    private var statusText: String {
        let state: String
        switch export.status {
        case .idle: state = "Nothing sent yet"
        case .sending: state = "Sending…"
        case .added(let worked): state = "Added \(worked.start.formatted(date: .omitted, time: .shortened))–\(worked.end.formatted(date: .omitted, time: .shortened))"
        case .failed(let message): state = message
        }
        guard let ends = export.signInEnds else { return state }
        return state + "\nClaude sign-in ends \(ends.formatted(date: .abbreviated, time: .omitted))"
    }
}
