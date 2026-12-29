import Foundation

/// Tells the second of two quick presses. A third one starts over:
/// `press(at: t)` → false, `press(at: t + 0.2)` → true, `press(at: t + 0.3)` → false.
public struct DoublePress: Sendable {
    private let within: TimeInterval
    private var first: Date?

    public init(within: TimeInterval) {
        self.within = within
    }

    public mutating func press(at now: Date) -> Bool {
        if let first, now.timeIntervalSince(first) <= within {
            self.first = nil
            return true
        }
        first = now
        return false
    }
}
