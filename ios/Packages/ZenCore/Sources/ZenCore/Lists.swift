import Foundation

public enum AlarmList {
    public static let recentDays = 30

    /// A wake-up set, or alarms with no set that ring one after the other.
    public struct Group: Equatable, Identifiable, Sendable {
        /// The set's, or that of the first alarm.
        public var id: UUID
        /// Nil for alarms with no set.
        public var name: String?
        public var alarms: [AlarmSpec]
    }

    public struct Groups: Equatable, Sendable {
        /// The soonest ring of any alarm, wherever it is in the list.
        public var next: Date?
        public var active: [Group]
        public var recent: [AlarmSpec]
    }

    /// Enabled alarms by what rings next, a wake-up set standing where its soonest alarm does. A skipped day
    /// moves an alarm down. Silence doesn't, so a set doesn't leave from under the finger that said "I'm awake".
    public static func groups(_ alarms: [AlarmSpec], setNames: [UUID: String], now: Date, calendar: Calendar) -> Groups {
        let dues: [(alarm: AlarmSpec, at: Date)] = alarms.filter(\.enabled).map {
            ($0, Planner.nextDue(of: $0, after: now, calendar: calendar) ?? .distantFuture)
        }
        let active = dues.sorted { $0.at == $1.at ? ordered($0.alarm, $1.alarm) : $0.at < $1.at }.map(\.alarm)
        return Groups(next: active.compactMap { Planner.nextRing(of: $0, after: now, calendar: calendar) }.min(),
                      active: grouped(active, setNames: setNames), recent: recent(alarms, now: now))
    }

    /// In the order given: a set comes where its first alarm is, and alarms with no set between two sets share a group.
    public static func grouped(_ alarms: [AlarmSpec], setNames: [UUID: String]) -> [Group] {
        var groups: [Group] = []
        for alarm in alarms {
            if let set = alarm.wakeSetID {
                if groups.contains(where: { $0.id == set }) { continue }
                groups.append(Group(id: set, name: setNames[set] ?? "Wake-up set", alarms: alarms.filter { $0.wakeSetID == set }))
            } else if let last = groups.last, last.name == nil {
                groups[groups.count - 1].alarms.append(alarm)
            } else {
                groups.append(Group(id: alarm.id, name: nil, alarms: [alarm]))
            }
        }
        return groups
    }

    /// Disabled alarms used in the last 30 days or pinned, last used first. The same alarm shows once, and not at
    /// all while it's on. Alarms at the same time sit together, where the last used of them is.
    private static func recent(_ alarms: [AlarmSpec], now: Date) -> [AlarmSpec] {
        let cutoff = now.addingTimeInterval(-Double(recentDays) * 86400)
        let on = Set(alarms.filter(\.enabled).map(settings))
        let rows = Dictionary(grouping: alarms.filter { !$0.enabled && ($0.pinned || $0.lastUsed >= cutoff) }, by: settings)
            .filter { !on.contains($0.key) }.values
            .compactMap { copies -> AlarmSpec? in
                var row = copies.max { ($0.pinned ? 1 : 0, $0.lastUsed) < ($1.pinned ? 1 : 0, $1.lastUsed) }
                row?.lastUsed = copies.map(\.lastUsed).max()!
                return row
            }
        let used = Dictionary(rows.map { ($0.time, $0.lastUsed) }, uniquingKeysWith: max)
        func key(_ a: AlarmSpec) -> (Date, Int, Int, Date, String) { (used[a.time]!, a.time.hour24, a.time.minute, a.lastUsed, a.id.uuidString) }
        return rows.sorted { key($0) > key($1) }
    }

    /// The off alarms one row in Recent stands for, itself included.
    public static func copies(of alarm: AlarmSpec, in alarms: [AlarmSpec]) -> Set<UUID> {
        Set(alarms.filter { !$0.enabled && settings($0) == settings(alarm) }.map(\.id)).union([alarm.id])
    }

    private static let noID = UUID()

    /// What makes two alarms the same: everything that was set, not which one it is or when it was used.
    private static func settings(_ alarm: AlarmSpec) -> AlarmSpec {
        var same = alarm
        same.id = noID
        same.enabled = false
        same.pinned = false
        same.lastUsed = .distantPast
        same.silencedThrough = nil
        // With repeat "None" the app chose the day, not the user.
        if alarm.preset == .next { same.rule = .weekly([]) }
        return same
    }

    /// Repeat days from Monday (weekdays before weekends), one-time alarms last by date, then time.
    private static func ordered(_ a: AlarmSpec, _ b: AlarmSpec) -> Bool {
        func days(_ rule: RepeatRule) -> [Int] {
            switch rule {
            case .weekly(let d): return d.map { ($0 + 5) % 7 }.sorted()
            case .once(let day): return [7, day.year, day.month, day.day]
            }
        }
        let x = days(a.rule), y = days(b.rule)
        return x == y ? (a.time.hour24, a.time.minute) < (b.time.hour24, b.time.minute) : x.lexicographicallyPrecedes(y)
    }

    /// Deletes disabled, unpinned alarms unused for 30+ days, and turns off
    /// one-time alarms whose date has passed.
    public static func ageOut(_ alarms: [AlarmSpec], now: Date, calendar: Calendar) -> [AlarmSpec] {
        let cutoff = now.addingTimeInterval(-Double(recentDays) * 86400)
        return alarms.compactMap { a in
            var a = a
            // Silenced isn't passed: the silence can still be taken back.
            if a.enabled, case .once = a.rule, Planner.nextDue(of: a, after: now, calendar: calendar) == nil {
                a.enabled = false
            }
            Planner.pruneSkips(&a, now: now, calendar: calendar)
            if !a.enabled && !a.pinned && a.lastUsed < cutoff { return nil }
            return a
        }
    }
}

public struct TimerRecent: Codable, Hashable, Identifiable, Sendable {
    public var duration: TimeInterval
    public var label: String
    public var lastUsed: Date
    public var pinned: Bool
    public var buildUp: TimerBuildUp?

    public init(duration: TimeInterval, label: String, lastUsed: Date, pinned: Bool = false, buildUp: TimerBuildUp? = nil) {
        self.duration = duration; self.label = label; self.lastUsed = lastUsed; self.pinned = pinned
        self.buildUp = buildUp
    }

    public var key: String {
        "\(Int(duration))|\(label.trimmingCharacters(in: .whitespaces).lowercased())"
            + (buildUp.map { "|zen \(Int($0.length)) \($0.steepness)" } ?? "")
    }
    public var id: String { key }

    public var durationText: String { TimerRecents.format(duration) }
}

public enum TimerRecents {
    public static let maxShown = 6
    public static let ageOutDays = 14

    /// Starting a timer updates its existing row instead of adding a duplicate.
    public static func record(_ recents: [TimerRecent], duration: TimeInterval, label: String,
                              buildUp: TimerBuildUp? = nil, now: Date) -> [TimerRecent] {
        var list = recents
        let new = TimerRecent(duration: duration, label: label, lastUsed: now, buildUp: buildUp)
        if let i = list.firstIndex(where: { $0.key == new.key }) {
            list[i].lastUsed = now
        } else {
            list.append(new)
        }
        return list
    }

    /// Pinned first, then most recent; unpinned rows unused for 14 days are dropped.
    public static func visible(_ recents: [TimerRecent], now: Date) -> [TimerRecent] {
        let cutoff = now.addingTimeInterval(-Double(ageOutDays) * 86400)
        let kept = recents.filter { $0.pinned || $0.lastUsed >= cutoff }
        let pinned = kept.filter(\.pinned).sorted { $0.duration < $1.duration }
        let rest = kept.filter { !$0.pinned }.sorted { $0.lastUsed > $1.lastUsed }
        return Array((pinned + rest).prefix(max(maxShown, pinned.count)))
    }

    public static func prune(_ recents: [TimerRecent], now: Date) -> [TimerRecent] {
        let cutoff = now.addingTimeInterval(-Double(ageOutDays) * 86400)
        return recents.filter { $0.pinned || $0.lastUsed >= cutoff }
    }

    public static func format(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        if s >= 86400 {
            let h = (s % 86400) / 3600
            return h > 0 ? "\(s / 86400) d \(h) h" : "\(s / 86400) d"
        }
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        if h > 0 { return sec > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : (m > 0 ? "\(h) h \(m) m" : "\(h) h") }
        if m > 0 { return sec > 0 ? String(format: "%d:%02d", m, sec) : "\(m) min" }
        return "\(sec) s"
    }
}

/// How long before a timer's end its build-up starts, as the timer form sets it: "10 minutes".
public struct ZenLead: Hashable, Sendable {
    public enum Unit: String, CaseIterable, Sendable {
        case minutes, hours, days, weeks
        public var seconds: TimeInterval {
            switch self {
            case .minutes: return 60
            case .hours: return 3600
            case .days: return 86400
            case .weeks: return 604800
            }
        }

        /// The most of this unit that fits in `left`. Nil is a timer whose end isn't set yet. The time between two dates
        /// can be a hair under the minute it should be, so a millisecond doesn't count.
        public func most(in left: TimeInterval?) -> Int { min(left.map { Int(($0 + 0.001) / seconds) } ?? 120, 120) }
    }

    public var amount: Int
    public var unit: Unit

    public init(_ amount: Int, _ unit: Unit) { self.amount = amount; self.unit = unit }

    public var seconds: TimeInterval { Double(amount) * unit.seconds }
    public var text: String { "\(amount) \(amount == 1 ? String(unit.rawValue.dropLast()) : unit.rawValue)" }

    /// The same, lowered to fit in `left`: in its own unit if one of those fits, or else in the next smaller one that
    /// does. Nil when less than a minute is left.
    public func fitted(to left: TimeInterval?) -> ZenLead? {
        guard let unit = Unit.allCases.last(where: { $0.seconds <= unit.seconds && $0.most(in: left) > 0 }) else { return nil }
        return ZenLead(unit == self.unit ? min(amount, unit.most(in: left)) : unit.most(in: left), unit)
    }
}

/// Zen on a timer: chimes that speed up over the last `length` seconds before it rings.
public struct TimerBuildUp: Codable, Hashable, Sendable {
    public var length: TimeInterval
    public var steepness: Double

    /// `lead` before the end, but never before the timer starts. Nil starts with the timer.
    public init(lead: TimeInterval?, of duration: TimeInterval, steepness: Double) {
        self.length = min(lead ?? duration, duration)
        self.steepness = steepness
    }
}

/// A running or paused timer. While it is paused, its end time moves with the clock.
public struct ActiveTimer: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID            // the AlarmKit alarm ID
    public var duration: TimeInterval
    public var label: String
    public var startedAt: Date
    public var pausedAt: Date?
    public var pausedTotal: TimeInterval = 0
    public var buildUp: TimerBuildUp?
    /// Rings as an alarm set for its end date instead of an iOS countdown.
    /// Optional, like `buildUp`, so timers saved before it existed still load.
    public var ringsAtDate: Bool?

    public init(id: UUID, duration: TimeInterval, label: String, startedAt: Date,
                buildUp: TimerBuildUp? = nil, ringsAtDate: Bool? = nil) {
        self.id = id; self.duration = duration; self.label = label; self.startedAt = startedAt
        self.buildUp = buildUp; self.ringsAtDate = ringsAtDate
    }

    /// A Zen countdown saved when those had their own screen: same end, same chimes.
    public init(_ c: ZenCountdown, now: Date) {
        let started = min(c.start, now)
        let duration = c.end.timeIntervalSince(started)
        self.init(id: c.id, duration: duration, label: c.label, startedAt: started,
                  buildUp: TimerBuildUp(lead: c.end.timeIntervalSince(c.start), of: duration, steepness: c.steepness),
                  ringsAtDate: true)
    }

    /// An iOS countdown is made for hours, not days, so longer timers ring at a date.
    public static func needsDate(duration: TimeInterval) -> Bool { duration > 86400 }

    /// Every chime of the build-up, past ones included. They hang off the end, so a pause moves them with it.
    public func chimes(at now: Date) -> [Date] {
        guard let buildUp else { return [] }
        let end = endDate(at: now)
        return ZenCurve.chimeTimes(start: end.addingTimeInterval(-buildUp.length), end: end, steepness: buildUp.steepness)
    }

    /// When it will ring; for a paused timer, when it would ring if resumed at `now`.
    public func endDate(at now: Date) -> Date {
        startedAt.addingTimeInterval(duration + pausedTotal + currentPause(at: now))
    }

    public func remaining(at now: Date) -> TimeInterval { endDate(at: now).timeIntervalSince(now) }

    /// True for the first minute of running, so a timer just started stands out.
    public func isNew(at now: Date) -> Bool {
        pausedAt == nil && duration - remaining(at: now) < min(60, duration)
    }

    public mutating func pause(at now: Date) {
        if pausedAt == nil { pausedAt = now }
    }

    public mutating func resume(at now: Date) {
        pausedTotal += currentPause(at: now)
        pausedAt = nil
    }

    /// Never negative, even if the clock is set back during the pause.
    private func currentPause(at now: Date) -> TimeInterval {
        pausedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0
    }
}

/// Timers can be set by length or by the clock time they should end.
public enum TimerEnd {
    /// `time` on `day`. For today (or no day), the next time the clock shows `time`: tomorrow if it has passed.
    public static func endDate(for time: ClockTime, on day: DayKey? = nil, now: Date, calendar: Calendar) -> Date {
        let today = DayKey(now, calendar: calendar)
        if let day, day > today, let d = day.date(at: time, calendar: calendar) { return d }
        if let d = today.date(at: time, calendar: calendar), d > now { return d }
        return today.adding(days: 1, calendar: calendar).date(at: time, calendar: calendar)!
    }

    /// "Ends at 10:42 AM", or "Ends at 1:15 AM tomorrow" when it crosses midnight.
    public static func endsText(at end: Date, now: Date, calendar: Calendar) -> String {
        "Ends at " + Format.timeAndDay(end, now: now, calendar: calendar)
    }
}
