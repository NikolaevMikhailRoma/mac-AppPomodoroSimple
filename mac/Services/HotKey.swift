import Carbon
import Foundation
import Observation
import PomodoroCore

/// ⌃⌥P in every app: once starts or pauses, twice finishes work or skips a break.
/// Registered with the system, which needs no Accessibility permission. Lives as long as the app.
@MainActor
@Observable
final class HotKey {
    static let once = "⌃⌥P"
    static let twice = "⌃⌥P P"

    private static let enabledKey = "HotKeyEnabled"
    private static let doublePress: TimeInterval = 0.4

    var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: Self.enabledKey)
            update()
        }
    }
    /// Why the shortcut does not work, for the Experimental tab.
    private(set) var problem: String?

    @ObservationIgnored var onPress: () -> Void = {}
    @ObservationIgnored var onDoublePress: () -> Void = {}

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var hotKey: EventHotKeyRef?
    @ObservationIgnored private var handler: EventHandlerRef?
    @ObservationIgnored private var isDown = false
    @ObservationIgnored private var presses = DoublePress(within: doublePress)

    init(defaults: UserDefaults) {
        self.defaults = defaults
        enabled = defaults.bool(forKey: Self.enabledKey)
        update()
    }

    private func update() {
        problem = nil
        if enabled { register() } else { unregister() }
    }

    private func register() {
        guard hotKey == nil else { return }
        var status = installHandler()
        if status == noErr {
            // The key's place on the keyboard, so any layout works.
            status = RegisterEventHotKey(UInt32(kVK_ANSI_P), UInt32(controlKey | optionKey),
                                         EventHotKeyID(signature: 0x504F_4D4F, id: 1),
                                         GetApplicationEventTarget(), 0, &hotKey)
        }
        if status != noErr { problem = "macOS did not give \(Self.once) to Pomodoro (error \(status))" }
    }

    private func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        isDown = false
    }

    private func installHandler() -> OSStatus {
        guard handler == nil else { return noErr }
        let events = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        return InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            let address = UInt(bitPattern: context)
            MainActor.assumeIsolated {
                guard let context = UnsafeRawPointer(bitPattern: address) else { return }
                let hotKey = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
                if pressed { hotKey.pressed() } else { hotKey.isDown = false }
            }
            return noErr
        }, events.count, events, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    private func pressed() {
        // Holding the key must not count as pressing it twice.
        guard !isDown else { return }
        isDown = true
        if presses.press(at: Date()) { onDoublePress() } else { onPress() }
    }
}
