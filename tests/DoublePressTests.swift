import Foundation
import Testing
@testable import PomodoroCore

@Suite struct DoublePressTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func presses(at offsets: [TimeInterval]) -> [Bool] {
        var double = DoublePress(within: 0.4)
        return offsets.map { double.press(at: start.addingTimeInterval($0)) }
    }

    @Test("two quick presses are a double one, two slow ones are not")
    func pair() {
        #expect(presses(at: [0, 0.3]) == [false, true])
        #expect(presses(at: [0, 0.5]) == [false, false])
    }

    @Test("the third quick press starts over")
    func third() {
        #expect(presses(at: [0, 0.2, 0.4]) == [false, true, false])
        #expect(presses(at: [0, 0.2, 0.4, 0.6]) == [false, true, false, true])
    }

    @Test("a slow press can begin a pair")
    func late() {
        #expect(presses(at: [0, 0.5, 0.7]) == [false, false, true])
    }

    /// The first press has already toggled the timer when the second one skips.
    @Test("toggle and skip end where a skip alone does")
    func toggleThenSkip() {
        for startedBefore in [false, true] {
            for onBreak in [false, true] {
                var alone = PomodoroEngine()
                if onBreak { _ = alone.skip(now: start) }
                if startedBefore { alone.start(now: start) }
                var pressed = alone
                pressed.toggle(now: start)
                _ = pressed.skip(now: start)
                _ = alone.skip(now: start)
                #expect(pressed.state == alone.state)
                #expect(pressed.runState == .idle)
            }
        }
    }
}
