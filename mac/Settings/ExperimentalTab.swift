import SwiftUI
import PomodoroCore
import PomodoroConfig
import PomodoroUI

struct ExperimentalTab: View {
    let calendar: CalendarExport
    let sync: SyncServer
    let timer: PomodoroTimer
    let metrics: SettingsWindowConfig

    var body: some View {
        VStack(spacing: 0) {
            // The pairing QR needs the whole box.
            if sync.pairing == nil {
                CalendarSection(export: calendar, timer: timer, metrics: metrics)
            }
            SectionHeader("Devices", metrics: metrics)
            DevicesSection(sync: sync, metrics: metrics)
        }
    }
}
