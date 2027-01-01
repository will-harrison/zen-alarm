import Foundation
import Testing
@testable import ZenAlarm
import ZenCore

/// An update must never cost anyone their alarms.
@MainActor
final class StateFileTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var file: StateFile { StateFile(url: folder.appendingPathComponent("state.json")) }

    init() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: folder) }

    /// When the samples were saved: a paused timer and a one-hour Zen countdown were under way.
    private let before = Date(timeIntervalSinceReferenceDate: 820_000_000)

    private func samples() throws -> [URL] {
        try #require(Bundle(for: StateFileTests.self).urls(forResourcesWithExtension: "json", subdirectory: nil))
    }
    private func copies() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.contains("unreadable-") }
    }

    /// Every file in SavedStates is in the form an earlier build wrote. All of them must load whole.
    @Test func everyEarlierBuildsFileLoadsWhole() throws {
        let all = try samples()
        #expect(!all.isEmpty)
        for sample in all {
            let data = try Data(contentsOf: sample)
            try data.write(to: file.url)
            let state = try file.load(now: before)
            #expect(!state.lostEntries && !state.unreadable, "\(sample.lastPathComponent)")

            // Nothing dropped on the way in: saving again gives back everything the old file held.
            try file.save(state)
            let old = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            let new = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
            for (key, value) in old where key != "countdowns" && key != "activeTimers" {
                #expect((value as AnyObject).isEqual(new[key]), "\(sample.lastPathComponent): \(key)")
            }
        }
        #expect(try copies().isEmpty)
    }

    /// Zen countdowns had their own screen until build 38. An update turns them into timers.
    @Test func savedZenCountdownsBecomeTimers() throws {
        for sample in try samples() {
            try Data(contentsOf: sample).write(to: file.url)
            let state = try file.load(now: before)
            let name = sample.lastPathComponent
            #expect(state.countdowns.isEmpty, "\(name)")
            // The plain timer is untouched; the countdown joins it.
            #expect(state.activeTimers.map(\.label) == ["Tea", "Leave"], "\(name)")
            #expect(state.activeTimers.first?.pausedAt == before + 60 && state.activeTimers.first?.buildUp == nil, "\(name)")
            let zen = try #require(state.activeTimers.last)
            let end = before + 3600
            #expect(zen.endDate(at: before) == end)
            #expect(zen.chimes(at: before) == ZenCurve.chimeTimes(start: before, end: end, steepness: 0.5))
            // Its iOS alarm keeps its ID, so the update doesn't touch it.
            #expect(AlarmScheduler.osID(zen) == AlarmScheduler.stableID("zen|\(zen.id.uuidString)|\(Int(end.timeIntervalSince1970))"))
            // Saved and loaded again, it's there once.
            try file.save(state)
            #expect(try file.load(now: before).activeTimers == state.activeTimers, "\(name)")
        }
    }

    @Test func oneBadEntryDoesNotTakeTheOthersWithIt() throws {
        let sample = try #require(try samples().first { $0.lastPathComponent == "build-22.json" })
        let broken = try String(contentsOf: sample, encoding: .utf8).replacingOccurrences(of: #""meridiem":"am""#, with: #""meridiem":"??""#)
        try Data(broken.utf8).write(to: file.url)
        let state = try file.load()
        #expect(state.alarms.map(\.time.display) == ["9:30 PM"])
        #expect(state.activeTimers.first?.label == "Tea" && state.places.count == 1)
        #expect(state.lostEntries && state.unreadable)
        #expect(try copies().map { try String(contentsOf: $0, encoding: .utf8) } == [broken])

        // Said until dismissed, but not a new loss at the next start.
        try file.save(state)
        let again = try file.load()
        #expect(again.unreadable && !again.lostEntries)
        #expect(try copies().count == 1)
    }

    @Test(arguments: ["", "{\"alarms\":[", "[]", "{\"alarms\":\"none\"}"])
    func aFileThatCannotBeReadAtAllIsKept(junk: String) throws {
        try Data(junk.utf8).write(to: file.url)
        let state = try file.load()
        #expect(state.alarms.isEmpty && state.lostEntries && state.unreadable)
        try file.save(PersistedState())
        #expect(try copies().map { try String(contentsOf: $0, encoding: .utf8) } == [junk])
    }

    /// Before the first unlock after a restart the file is there but can't be opened.
    /// That must not look like an empty list, which would then be saved over it.
    @Test func aFileThatCannotBeOpenedThrows() throws {
        try FileManager.default.createDirectory(at: file.url, withIntermediateDirectories: true)   // exists, not openable
        #expect(throws: (any Error).self) { try self.file.load() }
    }

    /// Files from before the holiday question have no answer for it, and "off" has to stick.
    @Test func turningTheHolidayQuestionOffIsKept() throws {
        try Data(contentsOf: try #require(try samples().first { $0.lastPathComponent == "build-58.json" })).write(to: file.url)
        var state = try file.load(now: before)
        #expect(state.holidayReminder == nil)
        state.holidayReminder = false
        try file.save(state)
        #expect(try file.load(now: before).holidayReminder == false)
    }

    /// The app can be closed between "I'm awake" and going back to sleep.
    @Test func anEndedSnoozeIsKept() throws {
        var state = PersistedState()
        state.endedSnoozes = [SnoozeInfo(osID: UUID(), specID: UUID(), label: "Work", until: before + 600)]
        try file.save(state)
        #expect(try file.load(now: before).endedSnoozes == state.endedSnoozes)
    }

    /// Alarms and recent timers saved with the old default follow the new one. A running timer, and a chosen steepness, don't change.
    @Test func theOldDefaultSteepnessFollowsTheNewOne() throws {
        func zen(_ steepness: Double) -> TimerBuildUp { TimerBuildUp(lead: nil, of: 600, steepness: steepness) }
        var state = PersistedState()
        state.alarms = [AlarmSpec(time: ClockTime(hour24: 7, minute: 0), rule: .weekly(RepeatRule.weekdays), zen: ZenBuildUp(steepness: ZenCurve.golden))]
        state.activeTimers = [ActiveTimer(id: UUID(), duration: 600, label: "Tea", startedAt: before, buildUp: zen(ZenCurve.golden))]
        state.timerRecents = [TimerRecent(duration: 600, label: "Tea", lastUsed: before, buildUp: zen(ZenCurve.golden)),
                              TimerRecent(duration: 600, label: "", lastUsed: before, buildUp: zen(0.7))]
        try file.save(state)
        let loaded = try file.load(now: before)
        #expect(loaded.alarms.map(\.zen?.steepness) == [ZenCurve.standard])
        #expect(loaded.timerRecents.map(\.buildUp?.steepness) == [ZenCurve.standard, 0.7])
        #expect(loaded.activeTimers == state.activeTimers)
    }

    @Test func firstLaunchHasNothingToSay() throws {
        let state = try file.load()
        #expect(state.alarms.isEmpty && !state.lostEntries && !state.unreadable)
        #expect(try copies().isEmpty)
    }

    /// iOS keeps ringing what the app can't read any more; what the app can read stays managed.
    @Test func onlyAlarmsTheAppCannotReadAreHeld() {
        let mine = UUID(), unread = UUID(), timer = UUID(), gone = UUID()
        #expect(AlarmScheduler.stillHeld([mine, unread, timer, gone], scheduled: [mine, unread, timer], known: [mine, timer]) == [unread])
    }
}
