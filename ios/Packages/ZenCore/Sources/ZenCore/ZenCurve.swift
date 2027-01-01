import Foundation

/// Progressive chime timing, after the Now & Zen Zen Alarm Clock.
///
/// A chime strikes at the start of the build-up, then at shrinking intervals:
/// chime k rings at `end - D * r^k` (D = build-up length, r = steepness).
/// Chimes stop being added once the gap between them drops below
/// max(2 s, 0.3% of D); then the real alarm rings at `end`.
/// The rule is scale-free: with the default, 3 minutes and 1 week both give 5 chimes.
public enum ZenCurve {
    public static let golden = (sqrt(5.0) - 1) / 2   // 1/φ ≈ 0.618
    public static let steepnessRange = 0.15...0.85
    /// Where the Steepness slider starts, and what every alarm uses.
    /// It gives 5 chimes, or fewer for a build-up under 2:51, which has no room for 5 with 2 seconds between them.
    public static let standard = 0.25

    /// What a saved steepness is now: one that was the default until build 96 follows the default.
    public static func current(_ saved: Double) -> Double { saved == golden ? standard : saved }

    public static func minGap(for duration: TimeInterval) -> TimeInterval {
        max(2, duration * 0.003)
    }

    public static func chimeTimes(start: Date, end: Date, steepness r: Double = standard) -> [Date] {
        let d = end.timeIntervalSince(start)
        guard d > 0 else { return [] }
        let r = min(max(r, steepnessRange.lowerBound), steepnessRange.upperBound)
        let gapFloor = minGap(for: d)
        var times: [Date] = []
        var remaining = d
        while remaining > 0 {
            times.append(end.addingTimeInterval(-remaining))
            let next = remaining * r
            if remaining - next < gapFloor { break }
            remaining = next
        }
        return times
    }
}

/// One chime of a build-up, and the ring it gets you ready for.
public struct ZenChime: Hashable, Sendable {
    public let at: Date
    public let ring: Date
    public let label: String

    public init(at: Date, ring: Date, label: String) {
        self.at = at; self.ring = ring; self.label = label
    }

    /// What its notice leads with. The day is a date, never "tomorrow": it can be read the day after it came.
    public func title(calendar: Calendar) -> String {
        "Rings at " + Format.timeAndDay(ring, now: ring, calendar: calendar)
            + (calendar.isDate(at, inSameDayAs: ring) ? "" : " " + Format.dayLabel(ring, calendar: calendar))
    }

    /// Every chime before each alarm's next ring and each running timer's end, past ones included, soonest first.
    public static func all(alarms: [AlarmSpec], timers: [ActiveTimer], now: Date, calendar: Calendar) -> [ZenChime] {
        let ofAlarms = alarms.flatMap { alarm -> [ZenChime] in
            guard let zen = alarm.zen, let ring = Planner.nextRing(of: alarm, after: now, calendar: calendar) else { return [] }
            return ZenCurve.chimeTimes(start: ring.addingTimeInterval(-Double(zen.minutes) * 60), end: ring, steepness: zen.steepness)
                .map { ZenChime(at: $0, ring: ring, label: alarm.displayLabel) }
        }
        let ofTimers = timers.filter { $0.pausedAt == nil }.flatMap { timer in
            timer.chimes(at: now).map { ZenChime(at: $0, ring: timer.endDate(at: now), label: timer.label.isEmpty ? "Timer" : timer.label) }
        }
        return (ofAlarms + ofTimers).sorted { $0.at < $1.at }
    }
}

/// A Zen countdown as earlier versions saved it. Zen is now a build-up on a timer
/// (`ActiveTimer.buildUp`); this stays so those files still load.
public struct ZenCountdown: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var label: String
    public var start: Date
    public var end: Date
    public var steepness: Double

    public init(id: UUID = UUID(), label: String, start: Date, end: Date, steepness: Double = ZenCurve.standard) {
        self.id = id; self.label = label; self.start = start; self.end = end; self.steepness = steepness
    }
}
