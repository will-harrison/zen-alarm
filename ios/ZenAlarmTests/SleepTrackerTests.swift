import Foundation
import Testing
@testable import ZenAlarm
import ZenCore

/// One tracker and one saved file, so one test at a time.
@MainActor
@Suite(.serialized)
final class SleepTrackerTests {
    private let tracker = SleepTracker.shared
    private let model = AppModel.shared
    private let before = AppModel.shared.state.sleepSessions
    private let file = StateFile(url: .applicationSupportDirectory.appending(path: "zenalarm-state.json"))

    init() { model.state.sleepSessions = [] }

    private func finish() async {
        await tracker.stop()
        model.state.sleepSessions = before
        model.save()
    }

    /// A call can take the microphone away. That's a gap in the night, not quiet minutes.
    @Test func timeNotHeardIsNotAQuietMinute() async throws {
        tracker.begin(plan: nil)
        tracker.minuteTick()
        #expect(tracker.session?.minutes.isEmpty == true)
        tracker.acc.addRMS(0.01)
        tracker.minuteTick()
        #expect(tracker.session?.minutes.count == 1)
        await finish()
    }

    /// iOS can end the app at any moment of the night. Whatever was heard by then has to be in the file.
    @Test func aNightThatIsNeverStoppedIsStillSaved() async throws {
        tracker.begin(plan: nil)
        let id = try #require(tracker.session?.id)
        for _ in 0..<5 {
            tracker.acc.addRMS(0.01)
            tracker.minuteTick()
        }
        let cut = try file.load().sleepSessions
        #expect(cut.map(\.id) == [id])
        #expect(cut.first?.minutes.count == 5)
        #expect(cut.first?.end == nil)

        // Stopped after all, it's the same night, not a second one.
        await tracker.stop()
        let whole = try file.load().sleepSessions
        #expect(whole.map(\.id) == [id])
        #expect(whole.first?.end != nil)
        await finish()
    }
}
