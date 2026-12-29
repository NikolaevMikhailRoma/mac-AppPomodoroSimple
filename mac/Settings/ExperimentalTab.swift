import SwiftUI
import PomodoroCore
import PomodoroConfig
import PomodoroUI

struct ExperimentalTab: View {
    @Bindable var hotKey: HotKey
    let calendar: CalendarExport
    let sync: SyncServer
    let timer: PomodoroTimer
    let metrics: SettingsWindowConfig

    var body: some View {
        VStack(spacing: 0) {
            // The pairing QR needs the whole box.
            if sync.pairing == nil {
                ToggleRow("Control the timer from any app with \(HotKey.once)", isOn: $hotKey.enabled, metrics: metrics)
                Hint(hotKey.problem ?? "Press P once to start or pause, twice to finish work or skip a break.", metrics: metrics)
                    .frame(maxWidth: .infinity, alignment: .leading)
                SectionHeader("Google Calendar", metrics: metrics)
                CalendarSection(export: calendar, timer: timer, metrics: metrics)
            }
            SectionHeader("Devices", metrics: metrics)
            DevicesSection(sync: sync, metrics: metrics)
        }
    }
}
