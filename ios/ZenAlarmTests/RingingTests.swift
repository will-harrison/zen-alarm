import AlarmKit
import AppIntents
import Foundation
import Testing
@testable import ZenAlarm
import ZenCore

/// "I'm awake" ends its set's snoozes in iOS too, not only in the app's own list, and quiets nothing else.
///
/// These alarms really ring, which can restart the simulator's Home Screen and leave the app's window
/// blank. Files run by name, so this one comes after ReportTests, which takes a picture of that window.
@MainActor
@Suite(.serialized)
struct RingingTests {
    private let model = AppModel.shared
    private let work = UUID(), gym = UUID()

    /// Runs with these alarms alone, then puts back what the app and iOS had.
    private func with(_ alarms: [AlarmSpec], _ body: () async throws -> Void) async throws {
        try #require(AlarmManager.shared.authorizationState == .authorized, "alarms aren't allowed in this simulator")
        let before = model.state, scheduled = Set(try AlarmManager.shared.alarms.map(\.id))
        defer {
            for alarm in (try? AlarmManager.shared.alarms) ?? [] where !scheduled.contains(alarm.id) {
                try? AlarmManager.shared.cancel(id: alarm.id)
            }
            model.state = before
            model.undo = nil
            model.lastError = nil
            model.save()
        }
        model.state.alarms = alarms
        model.state.snoozes = []
        model.state.endedSnoozes = []
        model.state.wakeSetNames = [work: "Work", gym: "Gym"]
        try await body()
    }

    private func osState(_ id: UUID) throws -> Alarm.State? { try AlarmManager.shared.alarms.first { $0.id == id }?.state }

    private func wait(for state: Alarm.State, _ id: UUID) async throws {
        for _ in 0..<300 {
            if try osState(id) == state { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        try #require(try osState(id) == state)
    }

    /// Lets the alarm really ring, then does what the Snooze button does. Returns its ID in iOS.
    private func ringAndSnooze(_ alarm: AlarmSpec) async throws -> UUID {
        let id = UUID()
        _ = try await AlarmManager.shared.schedule(id: id, configuration: AlarmScheduler.alarmConfig(alarm, osID: id, schedule: nil, preAlert: 1))
        try await wait(for: .alerting, id)
        _ = try await AlarmSnoozeIntent(osID: id.uuidString, specID: alarm.id.uuidString, label: alarm.displayLabel, minutes: 10).perform()
        try await wait(for: .countdown, id)
        return id
    }

    /// Due in an hour.
    private func alarm(_ rule: RepeatRule? = nil, set: UUID?) -> AlarmSpec {
        let due = Date() + 3600
        return AlarmSpec(time: ClockTime(due, calendar: model.calendar), rule: rule ?? .once(DayKey(due, calendar: model.calendar)),
                         snoozeMinutes: 10, wakeSetID: set)
    }

    /// iOS has nothing to count down, so it refuses. The app mustn't show a snooze that won't ring.
    @Test func aSnoozeIOSRefusesStillRings() async throws {
        let alarm = alarm(set: nil)
        try await with([alarm]) {
            _ = try await AlarmSnoozeIntent(osID: UUID().uuidString, specID: alarm.id.uuidString, label: "Tea", minutes: 10).perform()
            let snooze = try #require(model.state.snoozes.first)
            #expect(model.state.snoozes.count == 1)
            #expect(try osState(snooze.osID) == .countdown)
            #expect(abs((snooze.until ?? .distantPast).timeIntervalSinceNow - 600) < 10)
            #expect(model.lastError == nil)
        }
    }

    @Test(arguments: ["Lock Screen", "app"])
    func endsTheSetsSnoozeAndNothingElse(from place: String) async throws {
        let snoozed = alarm(.weekly(RepeatRule.everyDay), set: work), later = alarm(.weekly(RepeatRule.everyDay), set: work)
        let otherSet = alarm(set: gym), noSet = alarm(set: nil)
        try await with([snoozed, later, otherSet, noSet]) {
            let mine = try await ringAndSnooze(snoozed), others = [try await ringAndSnooze(otherSet), try await ringAndSnooze(noSet)]

            if place == "app" {
                await model.imUp(wakeSetID: work)
            } else {
                _ = try await ImUpIntent(wakeSetID: work.uuidString, alarmID: mine.uuidString).perform()
            }

            #expect(try osState(mine) == nil, "it would still ring")
            #expect(model.state.snoozes.map(\.osID) == others)
            for id in others { #expect(try osState(id) == .countdown) }
            // Every alarm still rings next time, the set's own included, and iOS has it.
            let now = Date(), scheduled = Set(try AlarmManager.shared.alarms.map(\.id))
            for alarm in model.state.alarms {
                #expect((alarm.silencedThrough != nil) == (alarm.wakeSetID == work))
                let next = try #require(Planner.nextRing(of: alarm, after: now, calendar: model.calendar))
                #expect(next < now + 2 * 86_400)
                #expect(scheduled.contains(AlarmScheduler.stableID(alarm.scheduleFingerprint + "|\(Int(next.timeIntervalSince1970))")))
            }
            #expect(model.lastError == nil)
        }
    }

    /// iOS has exactly what the screen says, with the switch on and after it's off again.
    @Test func iOSFollowsTheSwitch() async throws {
        let daily = RepeatRule.weekly(RepeatRule.everyDay)
        var first = alarm(daily, set: work), second = alarm(daily, set: work)
        first.time = ClockTime(Date() + 1800, calendar: model.calendar)
        second.snoozeMinutes = 0
        let others = [alarm(set: gym), alarm(set: nil)]
        try await with([first, second] + others) {
            @MainActor func scheduled() throws -> Set<UUID> { Set(try AlarmManager.shared.alarms.map(\.id)) }
            @MainActor func id(_ alarm: AlarmSpec, _ ring: Date) -> UUID { AlarmScheduler.stableID(alarm.scheduleFingerprint + "|\(Int(ring.timeIntervalSince1970))") }
            @MainActor func next(_ alarm: AlarmSpec) throws -> Date { try #require(Planner.nextRing(of: alarm, after: Date(), calendar: model.calendar)) }
            await model.sync()
            let before = try scheduled(), today = [id(first, try next(first)), id(second, try next(second))]
            #expect(before.isSuperset(of: today))

            await model.imUp(wakeSetID: work)
            #expect(try scheduled() == before.subtracting(today))
            await model.ringAgain(wakeSetID: work)
            #expect(try scheduled() == before)
            #expect(model.lastError == nil)
        }
    }

    /// Back to asleep, the snooze goes on as if nothing was tapped, also when there was no other alarm to silence.
    @Test(arguments: ["Lock Screen", "app"])
    func turningItOffBringsTheSnoozeBack(from place: String) async throws {
        var snoozed = alarm(.weekly(RepeatRule.everyDay), set: work)
        snoozed.time = ClockTime(Date() + 6 * 3600, calendar: model.calendar)
        try await with([snoozed]) {
            let id = try await ringAndSnooze(snoozed)
            let until = try #require(model.state.snoozes.first?.until)
            #expect(model.offersAwake(work, now: Date()) && !model.isAwake(work, now: Date()))
            if place == "app" {
                await model.imUp(wakeSetID: work)
            } else {
                _ = try await ImUpIntent(wakeSetID: work.uuidString, alarmID: id.uuidString).perform()
            }
            #expect(model.state.snoozes.isEmpty)
            #expect(model.isAwake(work, now: until - 1) && !model.isAwake(work, now: until))

            await model.ringAgain(wakeSetID: work)
            let again = try #require(model.state.snoozes.first)
            #expect(again.until == until)
            #expect(try osState(again.osID) == .countdown)
            #expect(model.state.endedSnoozes.isEmpty && !model.isAwake(work, now: Date()))
            #expect(model.lastError == nil)
        }
    }

    /// Its button stays on the Lock Screen, so it has to work.
    @Test func endsTheSnoozeOfAnAlarmDeletedSince() async throws {
        let snoozed = alarm(set: work)
        try await with([snoozed]) {
            let id = try await ringAndSnooze(snoozed)
            await model.delete(snoozed.id)
            try #require(try osState(id) == .countdown)
            _ = try await ImUpIntent(wakeSetID: work.uuidString, alarmID: id.uuidString).perform()
            #expect(try osState(id) == nil)
            #expect(model.state.snoozes.isEmpty)
        }
    }

    @Test func undoBringsTheSnoozeBackToo() async throws {
        let snoozed = alarm(set: work)
        try await with([snoozed]) {
            _ = try await ringAndSnooze(snoozed)
            let until = try #require(model.state.snoozes.first?.until)
            await model.imUp(wakeSetID: work)
            #expect(model.state.snoozes.isEmpty)
            await model.takeBack()
            #expect(model.state.alarms.map(\.silencedThrough) == [nil])
            let again = try #require(model.state.snoozes.first)
            #expect(again.until == until)
            #expect(try osState(again.osID) == .countdown)
        }
    }

    /// The rest of the set comes back, with no word about it being too late.
    @Test func undoAfterTheSnoozeWouldHaveRungStillBringsTheSetBack() async throws {
        let snoozed = alarm(set: work)
        try await with([snoozed]) {
            model.state.snoozes = [SnoozeInfo(osID: UUID(), specID: snoozed.id, label: "Alarm", until: Date() + 2)]
            await model.imUp(wakeSetID: work)
            try await Task.sleep(for: .seconds(2))
            await model.takeBack()
            #expect(model.state.alarms.map(\.silencedThrough) == [nil])
            #expect(model.state.snoozes.isEmpty)
            #expect(model.lastError == nil)
        }
    }

    /// Silenced with its set and taken back, an alarm that rings once is in iOS again.
    @Test func aOneTimeAlarmComesBackWithItsSet() async throws {
        let due = Date() + 3600
        let once = AlarmSpec(time: ClockTime(due, calendar: model.calendar), rule: .once(DayKey(due, calendar: model.calendar)), snoozeMinutes: 0, wakeSetID: work)
        try await with([once]) {
            @MainActor func scheduled() throws -> Set<UUID> { Set(try AlarmManager.shared.alarms.map(\.id)) }
            await model.sync()
            let before = try scheduled()
            await model.imUp(wakeSetID: work)
            #expect(try scheduled().count == before.count - 1)
            await model.ringAgain(wakeSetID: work)
            #expect(try scheduled() == before)
            #expect(model.lastError == nil)
        }
    }
}
