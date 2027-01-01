import AlarmKit
import Foundation
import Testing
@testable import ZenAlarm
import ZenCore

/// A finished timer rings until it's stopped, and has no Snooze.
///
/// These really ring, so like RingingTests they come after ReportTests, which needs the app's window.
@MainActor
@Suite(.serialized)
struct TimerRingTests {
    private let model = AppModel.shared
    private let scheduler = AlarmScheduler.shared

    private func osState(_ id: UUID) throws -> Alarm.State? { try AlarmManager.shared.alarms.first { $0.id == id }?.state }
    private func wait(for state: Alarm.State, _ id: UUID) async throws {
        for _ in 0..<300 where try osState(id) != state { try await Task.sleep(for: .milliseconds(100)) }
        try #require(try osState(id) == state)
    }
    private func allowed() throws {
        try #require(AlarmManager.shared.authorizationState == .authorized, "alarms aren't allowed in this simulator")
    }

    @Test(arguments: [true, false])
    func itsAlertHasNoSecondButton(countsDown: Bool) {
        let timer = AlarmScheduler.timerPresentation("Tea", countsDown: countsDown)
        #expect(timer.alert.secondaryButton == nil)
        #expect((timer.countdown != nil) == countsDown && (timer.paused != nil) == countsDown)
    }

    /// Both kinds of timer: an iOS countdown, and one that rings at a date.
    @Test(arguments: [true, false])
    func itRingsUntilStopped(countsDown: Bool) async throws {
        try allowed()
        let id: UUID
        if countsDown {
            id = try await scheduler.startTimer(duration: 2, label: "Tea")
        } else {
            id = UUID()
            let timer = ActiveTimer(id: id, duration: 3, label: "Tea", startedAt: Date(), ringsAtDate: true)
            _ = try await AlarmManager.shared.schedule(id: id, configuration: AlarmScheduler.dateTimerConfig(timer, osID: id))
        }
        defer { try? AlarmManager.shared.cancel(id: id) }
        try await wait(for: .alerting, id)
        _ = try await AlarmStopIntent(osID: id.uuidString, specID: "").perform()
        #expect(try osState(id) != .alerting)
    }

    /// One snoozed by the version before, which gave timers a snooze, isn't lost in the update and can be stopped.
    @Test func aTimerSnoozedBeforeTheUpdateStillRings() async throws {
        try allowed()
        let before = model.state
        defer { model.state = before; model.save() }
        let id = UUID()
        let old = AlarmSpec(label: "Tea", time: ClockTime(hour24: 7, minute: 0), rule: .weekly([]), snoozeMinutes: 1)
        _ = try await AlarmManager.shared.schedule(id: id, configuration: AlarmScheduler.alarmConfig(old, osID: id, schedule: nil, preAlert: 1))
        defer { try? AlarmManager.shared.cancel(id: id) }
        model.state.activeTimers = [ActiveTimer(id: id, duration: 1, label: "Tea", startedAt: Date())]
        try await wait(for: .alerting, id)
        _ = try await AlarmSnoozeIntent(osID: id.uuidString, specID: "", label: "Tea", minutes: 1).perform()
        try await wait(for: .countdown, id)
        await model.sync()
        #expect(try osState(id) == .countdown)
        #expect(model.state.snoozes.contains { $0.osID == id })
        await model.cancelSnooze(osID: id)
        #expect(try osState(id) == nil)
    }
}
