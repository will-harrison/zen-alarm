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
            let state = try file.load()
            #expect(!state.lostEntries && !state.unreadable, "\(sample.lastPathComponent)")

            // Nothing dropped on the way in: saving again gives back everything the old file held.
            try file.save(state)
            let old = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            let new = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
            for (key, value) in old {
                #expect((value as AnyObject).isEqual(new[key]), "\(sample.lastPathComponent): \(key)")
            }
        }
        #expect(try copies().isEmpty)
    }

    @Test func oneBadEntryDoesNotTakeTheOthersWithIt() throws {
        let sample = try #require(try samples().first { $0.lastPathComponent == "build-22.json" })
        let broken = try String(contentsOf: sample, encoding: .utf8).replacingOccurrences(of: #""meridiem":"am""#, with: #""meridiem":"??""#)
        try Data(broken.utf8).write(to: file.url)
        let state = try file.load()
        #expect(state.alarms.map(\.time.display) == ["9:30 PM"])
        #expect(state.activeTimers.count == 1 && state.places.count == 1)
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
