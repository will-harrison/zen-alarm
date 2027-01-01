import AlarmKit
import Foundation
import Testing
@testable import ZenAlarm
import ZenCore

/// What iOS has is what the app shows, however fast the taps come.
@MainActor
@Suite(.serialized)
struct SyncTests {
    private let model = AppModel.shared

    private func scheduled() throws -> Set<UUID> { Set(try AlarmManager.shared.alarms.map(\.id)) }

    /// Runs with no alarms, then puts back what the app and iOS had.
    private func alone(_ body: () async throws -> Void) async throws {
        try #require(AlarmManager.shared.authorizationState == .authorized, "alarms aren't allowed in this simulator")
        let before = model.state
        model.state.alarms = []
        await model.sync()
        let others = try scheduled()
        defer {
            for id in ((try? scheduled()) ?? []).subtracting(others) { try? AlarmManager.shared.cancel(id: id) }
            model.state = before
            model.undo = nil
            model.lastError = nil
            model.save()
        }
        try await body()
        await model.sync()
    }

    /// A set is 22 alarms in iOS, so turning it off can come while they're still being set.
    @Test func anAlarmTurnedOffWhileItsBeingSetStaysQuiet() async throws {
        try await alone {
            let none = try scheduled()
            let alarm = AlarmSpec(time: ClockTime(hour24: 5, minute: 1), rule: .weekly(RepeatRule.everyDay), wakeSetID: UUID())
            async let on: Void = model.upsert(alarm, setName: "Early")
            try await Task.sleep(for: .milliseconds(30))
            await model.setEnabled(alarm.id, false)
            await on
            #expect(model.state.alarms.first?.enabled == false)
            #expect(try scheduled() == none, "it would ring although it's off")
            #expect(model.lastError == nil)
        }
    }
}
