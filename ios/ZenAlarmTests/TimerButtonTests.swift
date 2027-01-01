import AlarmKit
import Foundation
import Testing
@testable import ZenAlarm
import ZenCore

/// Pause, Resume and Cancel on a timer do what they say in iOS too, and the app says so when they don't.
@MainActor
@Suite(.serialized)
struct TimerButtonTests {
    private let model = AppModel.shared

    private func osState(_ id: UUID) throws -> Alarm.State? { try AlarmManager.shared.alarms.first { $0.id == id }?.state }

    /// A 5 minute timer on its own. Afterwards the app has what it had before.
    private func withTimer(_ body: (UUID) async throws -> Void) async throws {
        try #require(AlarmManager.shared.authorizationState == .authorized, "alarms aren't allowed in this simulator")
        let before = model.state
        model.state.activeTimers = []
        model.lastError = nil
        await model.startTimer(duration: 300, label: "Tea")
        let id = try #require(model.state.activeTimers.first?.id)
        defer {
            try? AlarmManager.shared.cancel(id: id)
            model.state = before
            model.undo = nil
            model.lastError = nil
            model.save()
        }
        try await body(id)
    }

    @Test func eachButtonReachesIOS() async throws {
        try await withTimer { id in
            for _ in 0..<5 {
                await model.pauseTimer(id)
                try #require(try osState(id) == .paused)
                #expect(model.state.activeTimers.first?.pausedAt != nil)
                await model.resumeTimer(id)
                try #require(try osState(id) == .countdown)
                #expect(model.state.activeTimers.first?.pausedAt == nil)
            }
            await model.cancelTimer(id)
            try #require(try osState(id) == nil)
            #expect(model.state.activeTimers.isEmpty)
            #expect(model.lastError == nil)
        }
    }

    /// The Lock Screen's Cancel. Left in the list, it would count down to a ring that never comes.
    @Test func cancelledOnTheLockScreenItsGoneFromTheAppToo() async throws {
        try await withTimer { id in
            _ = try await CancelSnoozeIntent(alarmID: id.uuidString).perform()
            #expect(try osState(id) == nil)
            #expect(model.state.activeTimers.isEmpty)
        }
    }

    /// iOS has no such timer, so it refuses. The app mustn't say that it's running.
    @Test func aRefusedResumeStaysPausedAndSaysSo() async throws {
        try await withTimer { id in
            await model.pauseTimer(id)
            try AlarmManager.shared.cancel(id: id)
            await model.resumeTimer(id)
            #expect(model.state.activeTimers.first?.pausedAt != nil)
            #expect(model.lastError?.contains("won't ring") == true)
        }
    }

    @Test func aRefusedPauseKeepsRunningAndSaysSo() async throws {
        try await withTimer { id in
            try AlarmManager.shared.cancel(id: id)
            await model.pauseTimer(id)
            #expect(model.state.activeTimers.first?.pausedAt == nil)
            #expect(model.lastError != nil)
        }
    }

    /// Agreeing without doing it counts as a refusal, and a second try can work.
    @Test func itTriesAgain() async throws {
        try await withTimer { id in
            var asked = 0
            #expect(await AlarmScheduler.ask(id, for: .paused) { asked += 1; if asked == 2 { try AlarmManager.shared.pause(id: $0) } })
            #expect(asked == 2)
            #expect(await AlarmScheduler.ask(id, for: .countdown) { _ in asked += 1 } == false)
            #expect(asked == 5)
        }
    }

    /// Two taps in a row are one resume.
    @Test func twoTapsResumeOnce() async throws {
        try await withTimer { id in
            await model.pauseTimer(id)
            async let one: Void = model.resumeTimer(id)
            async let two: Void = model.resumeTimer(id)
            _ = await (one, two)
            try #require(try osState(id) == .countdown)
            #expect(model.lastError == nil)
        }
    }
}
