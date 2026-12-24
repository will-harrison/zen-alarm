import Foundation

/// One minute of overnight audio, already reduced to numbers.
public struct SleepMinute: Codable, Hashable, Sendable {
    public var start: Date
    /// Loudness-based activity, 0...1 (movement, rustling, talking).
    public var activity: Double
    public var snoring: Bool
    public var breathingHeard: Bool

    public init(start: Date, activity: Double, snoring: Bool, breathingHeard: Bool) {
        self.start = start; self.activity = activity; self.snoring = snoring; self.breathingHeard = breathingHeard
    }
}

public struct SleepSession: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var start: Date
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
            let mEnd = m.start.addingTimeInterval(60)
            if let last = episodes.last, m.start.timeIntervalSince(last.upperBound) <= 120 {
                episodes[episodes.count - 1] = last.lowerBound...mEnd
            } else {
                episodes.append(m.start...mEnd)
            }
        }
        return episodes
    }

    public var duration: TimeInterval { (end ?? minutes.last?.start ?? start).timeIntervalSince(start) }
}

public enum SmartWake {
    /// When to ring once light sleep is found: after a 3-minute build-up, but never past the target.
    public static func ringTime(now: Date, target: Date) -> Date {
        min(now.addingTimeInterval(180), target)
    }

    /// Light-sleep proxy: the last 3 minutes are clearly more active than the
    /// person's own baseline for the previous hour.
    public static func shouldWake(minutes: [SleepMinute], now: Date, target: Date, window: TimeInterval) -> Bool {
        guard now >= target.addingTimeInterval(-window), now < target else { return false }
        let recent = minutes.filter { $0.start > now.addingTimeInterval(-180) && $0.start <= now }
        let earlier = minutes.filter { $0.start <= now.addingTimeInterval(-180) && $0.start > now.addingTimeInterval(-3780) }
        guard recent.count >= 2, earlier.count >= 10 else { return false }
        let recentMean = recent.map(\.activity).reduce(0, +) / Double(recent.count)
        let sorted = earlier.map(\.activity).sorted()
        let baseline = sorted[sorted.count / 2]
        return recentMean > max(baseline * 2, 0.15)
    }
}
