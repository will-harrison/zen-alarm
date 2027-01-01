import Foundation
import Testing
@testable import ZenCore

/// Snooze starts at 10 minutes, or at the length two of the last three alarms with snooze share.
struct SnoozeHabitTests {
    private func alarm(_ snooze: Int, used: Int) -> AlarmSpec {
        AlarmSpec(time: ClockTime(hour24: 7, minute: 0), rule: .weekly(RepeatRule.weekdays), snoozeMinutes: snooze,
                  lastUsed: Date(timeIntervalSince1970: 1_800_000_000 + Double(used)))
    }

    @Test(arguments: [
        ([], 10), ([24], 10), ([24, 24], 24), ([24, 15], 10), ([24, 15, 24], 24), ([15, 24, 24], 24),
        ([24, 15, 5], 10), ([10, 10, 24, 24, 24], 10), ([5, 24, 24, 10, 10, 10], 24), ([0, 0, 24, 0, 24], 24),
    ])
    func followsWhatIsChosenTwice(newestFirst: [Int], usual: Int) {
        let alarms = newestFirst.enumerated().map { alarm($1, used: 50 - $0) }
        #expect(SnoozeHabit.alarm(alarms) == usual)
        #expect(SnoozeHabit.alarm(alarms.reversed()) == usual)      // the order of the list doesn't matter
    }
}
