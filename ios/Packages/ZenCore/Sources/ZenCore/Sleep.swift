import Foundation

/// One minute of overnight audio, already reduced to numbers.
public struct SleepMinute: Codable, Hashable, Sendable {
    public var start: Date
    /// How much of the minute was clearly louder than the room's quiet level, 0...1. Any noise counts.
    public var activity: Double
    public var snoring: Bool
    public var breathingHeard: Bool
    /// How sure the sound detector was at its surest that it heard snoring, 0...1. Nil when it
    /// didn't answer, and for nights from before this was saved: then no snoring proves nothing.
    public var snoreMatch: Double?

    /// From here on it counts as snoring.
    public static let snoreCutoff = 0.6

    public init(start: Date, activity: Double, snoring: Bool, breathingHeard: Bool, snoreMatch: Double? = nil) {
        self.start = start; self.activity = activity; self.snoring = snoring; self.breathingHeard = breathingHeard
        self.snoreMatch = snoreMatch
    }

    var end: Date { start.addingTimeInterval(60) }
}

public struct SleepSession: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var start: Date
    /// Nil while it's tracked, and for good when the app was closed before it was stopped.
    public var end: Date?
    public var minutes: [SleepMinute]
    public var smartWakeTarget: Date?
    public var smartWakeWindow: TimeInterval
    public var wokeAt: Date?

    public init(id: UUID = UUID(), start: Date, smartWakeTarget: Date?, smartWakeWindow: TimeInterval) {
        self.id = id; self.start = start; self.end = nil; self.minutes = []
        self.smartWakeTarget = smartWakeTarget; self.smartWakeWindow = smartWakeWindow; self.wokeAt = nil
    }

    /// Snoring minutes within 2 minutes of each other count as one episode.
    public var snoreEpisodes: [ClosedRange<Date>] {
        var episodes: [ClosedRange<Date>] = []
        for m in minutes where m.snoring {
            if let last = episodes.last, m.start.timeIntervalSince(last.upperBound) <= 120 {
                episodes[episodes.count - 1] = last.lowerBound...m.end
            } else {
                episodes.append(m.start...m.end)
            }
        }
        return episodes
    }

    /// When it was stopped or, if it never was, the last moment heard.
    public var lastMoment: Date { end ?? minutes.last?.end ?? start }
    public var duration: TimeInterval { lastMoment.timeIntervalSince(start) }

    /// The closest anything came to snoring. Nil if the detector never answered.
    public var snoreMatch: Double? { minutes.compactMap(\.snoreMatch).max() }
    /// How long the detector gave no answer.
    public var snoreUnchecked: TimeInterval { TimeInterval(minutes.filter { $0.snoreMatch == nil }.count * 60) }
}

/// How noisy a stretch of the night was. An estimate from sound: a microphone can't measure sleep stages.
public enum SleepZone: Int, CaseIterable, Sendable {
    case quiet, stirring, restless

    /// More noise than this is stirring: 3 seconds of a minute.
    public static let stirringAbove = 0.05
    /// More than this is restless: 9 seconds of a minute, where smart wake starts to listen up.
    public static let restlessAbove = SmartWake.leastNoise

    public init(noise: Double) {
        self = noise > Self.restlessAbove ? .restless : noise > Self.stirringAbove ? .stirring : .quiet
    }

    /// Minutes in a row in one zone.
    public struct Stretch: Equatable, Sendable {
        public var zone: SleepZone
        public var start: Date
        public var end: Date
    }
}

extension SleepSession {
    /// The night in zones. Each minute is averaged with the one before it, as smart wake does.
    /// Time the microphone didn't hear is left out.
    public var stretches: [SleepZone.Stretch] {
        var result: [SleepZone.Stretch] = []
        var previous: SleepMinute?
        for m in minutes {
            // Minutes are a little over 60 seconds apart.
            let before = previous.flatMap { m.start.timeIntervalSince($0.end) < 30 ? $0 : nil }
            let zone = SleepZone(noise: before.map { ($0.activity + m.activity) / 2 } ?? m.activity)
            if before != nil { result[result.count - 1].end = m.start }
            if before != nil, result.last?.zone == zone {
                result[result.count - 1].end = m.end
            } else {
                result.append(.init(zone: zone, start: m.start, end: m.end))
            }
            previous = m
        }
        return result
    }

    public func time(in zone: SleepZone) -> TimeInterval {
        stretches.filter { $0.zone == zone }.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
    }

    /// The morning it belongs to: from 6 PM on, the next day's.
    public func day(calendar: Calendar) -> DayKey {
        DayKey(calendar.date(byAdding: .hour, value: 6, to: start)!, calendar: calendar)
    }
}

/// The last 7 days, for the history.
public enum SleepWeek {
    /// Anything shorter is a nap or a try-out, and would pull the averages down.
    public static let shortestNight: TimeInterval = 3600

    /// Oldest first, today last.
    public static func days(now: Date, calendar: Calendar) -> [DayKey] {
        let today = DayKey(now, calendar: calendar)
        return (-6...0).map { today.adding(days: $0, calendar: calendar) }
    }

    /// The nights of those days, oldest first. One begun this evening belongs to tomorrow, and is in as well.
    public static func nights(_ nights: [SleepSession], now: Date, calendar: Calendar) -> [SleepSession] {
        guard let first = days(now: now, calendar: calendar).first else { return [] }
        return nights.filter { $0.day(calendar: calendar) >= first }.sorted { $0.start < $1.start }
    }

    /// Hours on the clock since midnight of `day`: -1.5 is 10:30 PM the evening before.
    public static func hours(of date: Date, on day: DayKey, calendar: Calendar) -> Double {
        let days = calendar.dateComponents([.day], from: day.startOfDay(calendar: calendar), to: calendar.startOfDay(for: date)).day ?? 0
        let clock = calendar.dateComponents([.hour, .minute], from: date)
        return Double(days * 24 + clock.hour!) + Double(clock.minute!) / 60
    }

    public static func average(_ zone: SleepZone, of nights: [SleepSession]) -> TimeInterval {
        nights.isEmpty ? 0 : nights.reduce(0) { $0 + $1.time(in: zone) } / Double(nights.count)
    }
}

/// When smart wake may ring: in the `window` before the first alarm of a set, or of one alarm by itself.
public struct SmartWakePlan: Hashable, Identifiable, Sendable {
    /// The alarm that rings first.
    public var alarmID: UUID
    public var wakeSetID: UUID?
    public var first: Date
    /// Nothing rings after this, snoozes included.
    public var last: Date
    public var window: TimeInterval

    public var id: UUID { wakeSetID ?? alarmID }
}

public enum SmartWake {
    /// A reminder to start sleep, and the ring it's for.
    public struct Reminder: Hashable, Sendable {
        public var at: Date
        public var ring: Date
        /// Minutes, or nil for no snooze.
        public var snooze: Int?

        public init(at: Date, ring: Date, snooze: Int?) { self.at = at; self.ring = ring; self.snooze = snooze }
    }

    /// Every alarm or set with smart wake on, the next to ring first.
    public static func plans(alarms: [AlarmSpec], now: Date, calendar: Calendar) -> [SmartWakePlan] {
        let groups = Dictionary(grouping: alarms.filter { $0.enabled && $0.smartWake != nil }) { $0.wakeSetID ?? $0.id }
        return groups.values.compactMap { members -> SmartWakePlan? in
            let rings = members.compactMap { a in Planner.nextRing(of: a, after: now, calendar: calendar).map { (alarm: a, at: $0) } }
            guard let first = rings.min(by: { $0.at < $1.at }), let minutes = first.alarm.smartWake else { return nil }
            // The same reach as stopping one alarm of a set: later ones are another wake-up.
            let last = rings.map(\.at).filter { $0 <= first.at.addingTimeInterval(WakeSet.silenceWindow) }.max() ?? first.at
            return SmartWakePlan(alarmID: first.alarm.id, wakeSetID: first.alarm.wakeSetID,
                                 first: first.at, last: last, window: TimeInterval(minutes * 60))
        }
        .sorted { $0.first < $1.first }
    }

    /// When to remind someone to start sleep: at each alarm's `bedtime`, the last one before it rings.
    public static func bedtimeReminders(alarms: [AlarmSpec], now: Date, calendar: Calendar) -> [Reminder] {
        reminders(alarms: alarms, now: now, calendar: calendar).filter { $0.at > now }
    }

    /// Whether a reminder snoozed until `time` still makes sense: tonight's has come, and its alarm rings later than that.
    public static func snoozedReminderFits(at time: Date, alarms: [AlarmSpec], now: Date, calendar: Calendar) -> Bool {
        reminders(alarms: alarms, now: now, calendar: calendar).contains { $0.at <= now && time < $0.ring }
    }

    /// One for each bedtime before a ring still ahead, past bedtimes too. It belongs to the first alarm it's for.
    private static func reminders(alarms: [AlarmSpec], now: Date, calendar: Calendar) -> [Reminder] {
        var first: [Date: Reminder] = [:]
        for alarm in alarms where alarm.enabled && alarm.smartWake != nil {
            guard let bedtime = alarm.bedtime else { continue }
            for ring in Planner.occurrences(of: alarm, after: now, calendar: calendar, horizonDays: 14) {
                let day = DayKey(ring, calendar: calendar)
                let evening = [day, day.adding(days: -1, calendar: calendar)]
                    .compactMap { $0.date(at: bedtime, calendar: calendar) }.first { $0 < ring }
                if let evening, ring < first[evening]?.ring ?? .distantFuture {
                    first[evening] = Reminder(at: evening, ring: ring, snooze: alarm.bedtimeSnooze)
                }
            }
        }
        return first.values.sorted { $0.at < $1.at }
    }

    /// Whether `alarm`, snoozed at `now`, would ring again no later than the last alarm of its set.
    /// Without smart wake there is no last moment, so it always does.
    public static func snoozeFits(_ alarm: AlarmSpec, at now: Date, alarms: [AlarmSpec], calendar: Calendar) -> Bool {
        guard alarm.smartWake != nil else { return true }
        guard let set = alarm.wakeSetID else { return false }
        let again = now.addingTimeInterval(TimeInterval(alarm.snoozeMinutes * 60))
        return alarms.filter { $0.wakeSetID == set && $0.enabled }.contains { other in
            Planner.occurrences(of: other, after: now, calendar: calendar, horizonDays: 1)
                .contains { $0 >= again && $0 <= now.addingTimeInterval(WakeSet.silenceWindow) }
        }
    }

    /// When to ring once light sleep is found: after a 3-minute build-up, but never past the target.
    public static func ringTime(now: Date, target: Date) -> Date {
        min(now.addingTimeInterval(180), target)
    }

    /// Whether to wake now: inside the window before the target, on the first sign of light sleep.
    public static func shouldWake(minutes: [SleepMinute], now: Date, target: Date, window: TimeInterval) -> Bool {
        now >= target.addingTimeInterval(-window) && now < target && soundsLight(minutes: minutes, now: now)
    }

    /// Below this, noise is never a sign of light sleep.
    public static let leastNoise = 0.15
    /// The longest window an alarm can have.
    public static let longestWindow: TimeInterval = 3600

    /// Light-sleep proxy: the last 2 minutes are clearly more active than the
    /// person's own baseline for the previous hour.
    private static func soundsLight(minutes: [SleepMinute], now: Date) -> Bool {
        let recent = minutes.filter { $0.start > now.addingTimeInterval(-180) && $0.start <= now }
        let earlier = minutes.filter { $0.start <= now.addingTimeInterval(-180) && $0.start > now.addingTimeInterval(-3780) }
        guard recent.count >= 2, earlier.count >= 10 else { return false }
        let recentMean = recent.map(\.activity).reduce(0, +) / Double(recent.count)
        let sorted = earlier.map(\.activity).sorted()
        let baseline = sorted[sorted.count / 2]
        return recentMean > max(baseline * 2, leastNoise)
    }

    /// A good moment to wake on a night that's over.
    public struct Example: Equatable, Sendable {
        public var at: Date
        /// The alarm it goes by: the one smart wake was on for, or else one at the end of the night.
        public var target: Date
        public var window: TimeInterval
        /// False if nothing in the window stood out. Then it's the last moment before it that did.
        public var inWindow: Bool
    }

    /// What smart wake makes of a night that's over, by the same rule. Nil if no moment stood out.
    public static func example(in night: SleepSession) -> Example? {
        let target = night.smartWakeTarget ?? night.lastMoment
        let window = night.smartWakeTarget == nil ? longestWindow : night.smartWakeWindow
        var last: Date?
        for (i, minute) in night.minutes.enumerated() where minute.end < target {
            // The rule looks back 63 minutes.
            guard soundsLight(minutes: Array(night.minutes[max(0, i - 64)...i]), now: minute.end) else { continue }
            if minute.end >= target.addingTimeInterval(-window) {
                return Example(at: minute.end, target: target, window: window, inWindow: true)
            }
            last = minute.end
        }
        return last.map { Example(at: $0, target: target, window: window, inWindow: false) }
    }
}
