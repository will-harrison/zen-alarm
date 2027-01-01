import Foundation
import ZenCore

/// The app's one saved file. An update must never cost anyone their alarms, so
/// whatever can't be read is kept in a copy beside it, never saved over.
struct StateFile {
    let url: URL

    /// Throws when the file is there but can't be opened or copied just now (it is
    /// locked until the first unlock after a restart). Nothing may be saved until this succeeds.
    func load(now: Date = Date()) throws -> PersistedState {
        guard FileManager.default.fileExists(atPath: url.path) else { return PersistedState() }
        let data = try Data(contentsOf: url)
        var state: PersistedState
        do {
            state = try JSONDecoder().decode(PersistedState.self, from: data)
        } catch {
            state = PersistedState()
            state.lostEntries = true
        }
        if state.lostEntries {
            try data.write(to: url.appendingPathExtension("unreadable-\(UUID().uuidString)"), options: .atomic)
            state.unreadable = true
        }
        // Zen countdowns had their own screen once. Now they're timers with a build-up.
        state.activeTimers += state.countdowns.filter { $0.end > now }.map { ActiveTimer($0, now: now) }
        state.countdowns = []
        // Alarms and recent timers saved with the old default steepness get today's. A running timer keeps its own.
        for i in state.alarms.indices {
            if let saved = state.alarms[i].zen?.steepness { state.alarms[i].zen?.steepness = ZenCurve.current(saved) }
        }
        for i in state.timerRecents.indices {
            if let saved = state.timerRecents[i].buildUp?.steepness { state.timerRecents[i].buildUp?.steepness = ZenCurve.current(saved) }
        }
        return state
    }

    func save(_ state: PersistedState) throws {
        try JSONEncoder().encode(state).write(to: url, options: .atomic)
    }
}

extension PersistedState {
    private struct Entry<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) { value = try? T(from: decoder) }
    }

    /// Every field may be missing (an older version wrote the file), and lists are read
    /// entry by entry, so one that can't be read doesn't take the others with it.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        var lost = false
        func read<T: Decodable>(_ key: CodingKeys, or empty: T) -> T {
            guard c.contains(key) else { return empty }
            if let value = try? c.decode(T.self, forKey: key) { return value }
            lost = true
            return empty
        }
        func list<T: Decodable>(_ key: CodingKeys) -> [T] {
            let entries: [Entry<T>] = read(key, or: [])
            let values = entries.compactMap(\.value)
            if values.count < entries.count { lost = true }
            return values
        }
        self.init()
        alarms = list(.alarms)
        timerRecents = list(.timerRecents)
        activeTimers = list(.activeTimers)
        countdowns = list(.countdowns)
        places = list(.places)
        sleepSessions = list(.sleepSessions)
        snoozes = list(.snoozes)
        endedSnoozes = list(.endedSnoozes)
        managedIDs = read(.managedIDs, or: [])
        wakeSetNames = read(.wakeSetNames, or: [:])
        unreadable = read(.unreadable, or: false)
        heldIDs = read(.heldIDs, or: [])
        holidayReminder = read(.holidayReminder, or: nil)
        lostEntries = lost
    }
}
