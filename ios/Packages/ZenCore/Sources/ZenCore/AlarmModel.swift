import Foundation

public enum RepeatRule: Codable, Hashable, Sendable {
    /// Rings once on a specific day (any date, not just the next 24 hours).
    case once(DayKey)
    /// Weekdays use Calendar numbering: 1 = Sunday ... 7 = Saturday.
    case weekly(Set<Int>)

    public static let weekdays: Set<Int> = [2, 3, 4, 5, 6]
    public static let weekends: Set<Int> = [1, 7]
    public static let everyDay: Set<Int> = Set(1...7)

    public enum Preset: String, CaseIterable, Sendable {
        /// `next` rings the next time that hour comes around. `once` rings on a date; it can't be chosen
        /// any more, but alarms saved with it keep their date.
        case next = "None", once = "Once", custom = "Custom", weekdays = "Weekdays", weekends = "Weekends", everyDay = "Every day"
    }

    /// How the editor lays the choices out.
    public static let presetRows: [[Preset]] = [[.next, .custom], [.weekdays, .weekends, .everyDay]]

    public var preset: Preset {
        switch self {
        case .once: return .once
        case .weekly(let d) where d == Self.weekdays: return .weekdays
        case .weekly(let d) where d == Self.weekends: return .weekends
        case .weekly(let d) where d == Self.everyDay: return .everyDay
        case .weekly: return .custom
        }
    }

    public func summary(calendar: Calendar) -> String {
        switch self {
        case .once(let day):
            return Format.dayLabel(day.startOfDay(calendar: calendar), calendar: calendar)
        case .weekly(let days):
            switch preset {
            case .weekdays, .weekends, .everyDay: return preset.rawValue
            default:
                let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
                // Show Monday first, the way people read a week.
                return [2, 3, 4, 5, 6, 7, 1].filter(days.contains).map { names[$0 - 1] }.joined(separator: ", ")
            }
        }
    }

    public var isRepeating: Bool { if case .weekly = self { return true } else { return false } }
}

/// Optional Zen build-up before a regular alarm.
public struct ZenBuildUp: Codable, Hashable, Sendable {
    public var minutes: Int
    public var steepness: Double
    public init(minutes: Int = 10, steepness: Double = ZenCurve.standard) {
        self.minutes = minutes
        self.steepness = steepness
    }

    public static let most = 60

    /// The most minutes `alarm` can have. One that rings once has only the time left until then. A repeating
    /// one keeps what was chosen, because only its first build-up could be cut short.
    public static func most(for alarm: AlarmSpec, now: Date, calendar: Calendar) -> Int {
        guard !alarm.rule.isRepeating, let ring = Planner.nextRing(of: alarm, after: now, calendar: calendar) else { return most }
        return min(max(Int(ring.timeIntervalSince(now) / 60), 1), most)
    }
}

public struct AlarmSpec: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var label: String
    public var time: ClockTime
    public var rule: RepeatRule
    /// Set for repeat "None": `rule` is a `.once` whose day the app chose, not the user.
    /// Optional, so alarms saved before it existed still load.
    public var ringsNextTime: Bool?
    public var enabled: Bool
    /// 0 = no snooze.
    public var snoozeMinutes: Int
    public var skipDays: Set<DayKey>
    /// Alarms sharing a wakeSetID form a wake-up set: stopping one silences the rest.
    public var wakeSetID: UUID?
    public var zen: ZenBuildUp?
    public var sound: String
    public var pinned: Bool
    public var lastUsed: Date
    /// Rings at or before this moment are silenced ("I'm awake" in a wake-up set).
    public var silencedThrough: Date?
    /// Minutes before the first alarm of its set (or before this one) that smart wake may ring. Nil is off.
    /// Shared by a whole set. Optional, so alarms saved before it existed still load.
    public var smartWake: Int?
    /// When to remind the user to start sleep the night before. Goes with `smartWake`: nil is no reminder.
    public var bedtime: ClockTime?
    /// Minutes until that reminder comes back after Snooze. Nil is no snooze.
    public var bedtimeSnooze: Int?

    public init(id: UUID = UUID(), label: String = "", time: ClockTime, rule: RepeatRule, ringsNextTime: Bool? = nil,
                enabled: Bool = true, snoozeMinutes: Int = 0, skipDays: Set<DayKey> = [],
                wakeSetID: UUID? = nil, zen: ZenBuildUp? = nil, sound: String = "zen-chime.wav",
                pinned: Bool = false, lastUsed: Date = Date()) {
        self.id = id; self.label = label; self.time = time; self.rule = rule
        self.ringsNextTime = ringsNextTime
        self.enabled = enabled; self.snoozeMinutes = snoozeMinutes; self.skipDays = skipDays
        self.wakeSetID = wakeSetID; self.zen = zen; self.sound = sound
        self.pinned = pinned; self.lastUsed = lastUsed
        self.silencedThrough = nil
    }

    /// What the New Alarm screen opens with.
    public static func new(now: Date, calendar: Calendar) -> AlarmSpec {
        let first = calendar.nextDate(after: now, matching: DateComponents(minute: 0, second: 0), matchingPolicy: .nextTime)!    // the next full hour
        let time = ClockTime(hour24: calendar.component(.hour, from: first), minute: 0)
        return AlarmSpec(time: time, rule: .once(DayKey(first, calendar: calendar)), ringsNextTime: true)    // no repeat
    }

    public var preset: RepeatRule.Preset { ringsNextTime == true ? .next : rule.preset }

    public func repeatSummary(calendar: Calendar) -> String {
        preset == .next ? "No repeat" : rule.summary(calendar: calendar)
    }

    public var displayLabel: String { label.isEmpty ? "Alarm" : label }

    /// Fingerprint of everything that changes what gets scheduled with the OS.
    /// An edit produces a new fingerprint, so stale OS alarms get replaced.
    public var scheduleFingerprint: String {
        let rulePart: String
        switch rule {
        case .once(let d): rulePart = "once:\(d)"
        case .weekly(let s): rulePart = "wk:" + s.sorted().map(String.init).joined(separator: ",")
        }
        return "\(id.uuidString)|\(time.hour24):\(time.minute)|\(rulePart)|snz\(snoozeMinutes)|\(label)|\(sound)"
    }
}

/// Where a snooze starts when it's turned on: 10 minutes, or the length that two of the last three used
/// alarms with a snooze share. Read from the alarms themselves, so nothing is kept about what was chosen.
public enum SnoozeHabit {
    public static func alarm(_ alarms: [AlarmSpec]) -> Int {
        usual(alarms) { $0.snoozeMinutes > 0 ? $0.snoozeMinutes : nil }
    }

    /// The bedtime reminder's own. A wake-up set shares one reminder, so it counts once.
    public static func bedtime(_ alarms: [AlarmSpec]) -> Int {
        let onePerSet = Dictionary(grouping: alarms) { $0.wakeSetID ?? $0.id }.values.compactMap { $0.max { $0.lastUsed < $1.lastUsed } }
        return usual(onePerSet, \.bedtimeSnooze)
    }

    private static func usual(_ alarms: [AlarmSpec], _ minutes: (AlarmSpec) -> Int?) -> Int {
        let last = alarms.sorted { $0.lastUsed > $1.lastUsed }.compactMap(minutes).prefix(3)
        return last.first { length in last.filter { $0 == length }.count > 1 } ?? 10
    }
}

/// What the OS should have scheduled for one alarm.
public enum SchedulePlan: Equatable, Sendable {
    case none
    /// System weekly repeat. Robust even if the app is never opened.
    case weekly(hour: Int, minute: Int, weekdays: [Int])
    /// Individual dates (needed for skips and wake-up sets).
    case dates([Date])
}

public enum Planner {
    public static let horizonDays = 21

    /// Ring times from `now` (exclusive) through `horizonDays`, skips removed.
    public static func occurrences(of alarm: AlarmSpec, after now: Date, calendar: Calendar,
                                   horizonDays: Int = horizonDays, includeSkipped: Bool = false) -> [Date] {
        let cutoff = max(now, includeSkipped ? now : (alarm.silencedThrough ?? now))
        let today = DayKey(now, calendar: calendar)
        switch alarm.rule {
        case .once(let day):
            guard let d = day.date(at: alarm.time, calendar: calendar), d > cutoff else { return [] }
            return [d]
        case .weekly(let days):
            guard !days.isEmpty else { return [] }
            return (0...horizonDays).compactMap { offset -> Date? in
                let day = today.adding(days: offset, calendar: calendar)
                guard days.contains(day.weekday(calendar: calendar)) else { return nil }
                if !includeSkipped && alarm.skipDays.contains(day) { return nil }
                guard let d = day.date(at: alarm.time, calendar: calendar), d > cutoff else { return nil }
                return d
            }
        }
    }

    public static func nextRing(of alarm: AlarmSpec, after now: Date, calendar: Calendar) -> Date? {
        guard alarm.enabled else { return nil }
        if case .once = alarm.rule { return occurrences(of: alarm, after: now, calendar: calendar).first }
        // Look far enough ahead to get past long skip ranges, but only when the week ahead has no ring.
        return [7, 400].lazy.compactMap { occurrences(of: alarm, after: now, calendar: calendar, horizonDays: $0).first }.first
    }

    /// The next ring that isn't skipped, silenced or not: where the alarm stands in the day.
    public static func nextDue(of alarm: AlarmSpec, after now: Date, calendar: Calendar) -> Date? {
        var alarm = alarm
        alarm.silencedThrough = nil
        return nextRing(of: alarm, after: now, calendar: calendar)
    }

    /// True while the next time it's set for is skipped. Skips of a later day don't count: it still rings before that.
    public static func skipsNext(_ alarm: AlarmSpec, now: Date, calendar: Calendar) -> Bool {
        guard alarm.enabled, alarm.rule.isRepeating,
              let next = occurrences(of: alarm, after: now, calendar: calendar, horizonDays: 7, includeSkipped: true).first else { return false }
        return alarm.skipDays.contains(DayKey(next, calendar: calendar))
    }

    public static func plan(for alarm: AlarmSpec, now: Date, calendar: Calendar) -> SchedulePlan {
        guard alarm.enabled else { return .none }
        switch alarm.rule {
        case .once:
            let o = occurrences(of: alarm, after: now, calendar: calendar)
            return o.isEmpty ? .none : .dates(o)
        case .weekly(let days):
            let today = DayKey(now, calendar: calendar)
            let horizonEnd = today.adding(days: horizonDays, calendar: calendar)
            let skipsAhead = alarm.skipDays.contains { $0 >= today && $0 <= horizonEnd }
            let silenced = (alarm.silencedThrough ?? .distantPast) > now
            if alarm.wakeSetID == nil && !skipsAhead && !silenced {
                return .weekly(hour: alarm.time.hour24, minute: alarm.time.minute, weekdays: days.sorted())
            }
            return .dates(occurrences(of: alarm, after: now, calendar: calendar))
        }
    }

    /// "Skipping Thu, Dec 24 · resumes Mon, Dec 28", or nil when neither the next ring nor tomorrow is skipped.
    public static func skipStatus(of alarm: AlarmSpec, now: Date, calendar: Calendar) -> String? {
        guard alarm.enabled, alarm.rule.isRepeating else { return nil }
        let all = occurrences(of: alarm, after: now, calendar: calendar, horizonDays: 400, includeSkipped: true)
        let tomorrow = DayKey(now, calendar: calendar).adding(days: 1, calendar: calendar)
        guard let start = all.firstIndex(where: { alarm.skipDays.contains(DayKey($0, calendar: calendar)) }),
              start == 0 || DayKey(all[start], calendar: calendar) <= tomorrow else { return nil }
        let skipped = all[start...].prefix { alarm.skipDays.contains(DayKey($0, calendar: calendar)) }
        var text = "Skipping " + Format.dayLabel(all[start], calendar: calendar)
        if skipped.count > 1 { text += " +\(skipped.count - 1) more" }
        if let resume = all.dropFirst(start + skipped.count).first {
            text += " · resumes " + Format.dayLabel(resume, calendar: calendar)
        }
        return text
    }

    /// Removes skip days that are already in the past.
    public static func pruneSkips(_ alarm: inout AlarmSpec, now: Date, calendar: Calendar) {
        let today = DayKey(now, calendar: calendar)
        alarm.skipDays = alarm.skipDays.filter { $0 >= today }
    }

    /// The next ring day of a repeating alarm, for "Skip next".
    public static func nextRingDay(of alarm: AlarmSpec, now: Date, calendar: Calendar) -> DayKey? {
        nextRing(of: alarm, after: now, calendar: calendar).map { DayKey($0, calendar: calendar) }
    }
}

public enum WakeSet {
    public static let silenceWindow: TimeInterval = 4 * 3600
}

extension WakeSet {
    public static let maxNameLength = 40

    /// The name to save, or nil when nothing usable was typed.
    public static func cleanName(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(maxNameLength))
    }

    /// Names (or renames) a set. A name another set already has joins that set instead.
    public static func assign(name: String, to id: UUID, names: [UUID: String]) -> (id: UUID, names: [UUID: String]) {
        guard let clean = cleanName(name) else { return (id, names) }
        if let used = names.first(where: { $0.key != id && $0.value.lowercased() == clean.lowercased() }) {
            return (used.key, names)
        }
        var names = names
        names[id] = clean
        return (id, names)
    }

    /// Names for the sets that still have alarms. A set saved before names existed
    /// gets the one the app used to show, "Set from 6:30 AM".
    public static func names(for alarms: [AlarmSpec], keeping names: [UUID: String]) -> [UUID: String] {
        let sets = Dictionary(grouping: alarms.filter { $0.wakeSetID != nil }, by: { $0.wakeSetID! })
        var result = names.filter { sets[$0.key] != nil }
        for (id, members) in sets where result[id] == nil {
            guard let first = members.map(\.time).min(by: { ($0.hour24, $0.minute) < ($1.hour24, $1.minute) }) else { continue }
            let base = "Set from \(first.display)"
            var name = base, n = 2
            while result.values.contains(name) { name = "\(base) \(n)"; n += 1 }
            result[id] = name
        }
        return result
    }

    /// Smart wake is a setting of the whole set: what was just chosen on one alarm goes for the others.
    public static func shareSmartWake(from alarm: AlarmSpec, alarms: inout [AlarmSpec]) {
        guard let set = alarm.wakeSetID else { return }
        for i in alarms.indices where alarms[i].wakeSetID == set {
            alarms[i].smartWake = alarm.smartWake
            alarms[i].bedtime = alarm.bedtime
            alarms[i].bedtimeSnooze = alarm.bedtimeSnooze
        }
    }

    /// "I'm awake": silences the set's alarms through its last one in the next 4 hours, and no further,
    /// so it ends by itself. Returns that last ring, or nil when there was nothing left to silence.
    /// `stopped` is the alarm that was just stopped: moved to a later time while it rang, it still rings.
    @discardableResult
    public static func imUp(setID: UUID, alarms: inout [AlarmSpec], now: Date, calendar: Calendar, stopped: UUID? = nil) -> Date? {
        let others = alarms.indices.filter { alarms[$0].wakeSetID == setID && alarms[$0].enabled && alarms[$0].id != stopped }
        let last = rings(others.map { alarms[$0] }, after: now, through: now + silenceWindow, calendar: calendar).max()
        for i in others { alarms[i].silencedThrough = last }
        return last
    }

    /// Whether to offer "I'm awake": from an hour before the set's first alarm until its last.
    /// A snoozed alarm of the set is its next alarm. Not while its next alarm is skipped.
    public static func canBeAwake(setID: UUID, alarms: [AlarmSpec], snoozed: Bool, now: Date, calendar: Calendar) -> Bool {
        if snoozed { return true }
        let set = alarms.filter { $0.wakeSetID == setID }, active = set.filter(\.enabled)
        guard let next = active.compactMap({ Planner.nextDue(of: $0, after: now, calendar: calendar) }).min() else { return false }
        let skips = active.flatMap { Planner.occurrences(of: $0, after: now, calendar: calendar, horizonDays: 7, includeSkipped: true).prefix(1) }
        if skips.contains(where: { $0 < next }) { return false }
        if next <= now + 3600 { return true }
        // Between its first and last. A one-time alarm is turned off once it has rung.
        return rings(set.filter { $0.enabled || !$0.rule.isRepeating }, after: now - silenceWindow, through: now, calendar: calendar)
            .contains { next <= $0 + silenceWindow }
    }

    /// Every ring that isn't skipped, silenced or not.
    private static func rings(_ alarms: [AlarmSpec], after start: Date, through end: Date, calendar: Calendar) -> [Date] {
        alarms.flatMap { alarm in
            var alarm = alarm
            alarm.silencedThrough = nil
            return Planner.occurrences(of: alarm, after: start, calendar: calendar, horizonDays: 1).filter { $0 <= end }
        }
    }
}
