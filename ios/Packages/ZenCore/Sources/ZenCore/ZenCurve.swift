import Foundation

/// Progressive chime timing, after the Now & Zen Zen Alarm Clock.
///
/// A chime strikes at the start of the build-up, then at shrinking intervals:
/// chime k rings at `end - D * r^k` (D = build-up length, r = steepness).
/// Chimes stop being added once the gap between them drops below
/// max(2 s, 0.3% of D); then the real alarm rings at `end`.
/// The rule is scale-free, so 10 minutes and 1 week both give about 11 chimes.
public enum ZenCurve {
    public static let golden = (sqrt(5.0) - 1) / 2   // 1/φ ≈ 0.618
    public static let steepnessRange = 0.40...0.85

    public static func minGap(for duration: TimeInterval) -> TimeInterval {
        max(2, duration * 0.003)
    }

    public static func chimeTimes(start: Date, end: Date, steepness r: Double = golden) -> [Date] {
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

/// A Zen countdown to any deadline, at any time scale.
public struct ZenCountdown: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var label: String
    public var start: Date
    public var end: Date
    public var steepness: Double

    public init(id: UUID = UUID(), label: String, start: Date, end: Date, steepness: Double = ZenCurve.golden) {
        self.id = id; self.label = label; self.start = start; self.end = end; self.steepness = steepness
    }

    /// When the build-up starts: `lead` before the deadline but never in the past, or right away when nil.
    public static func buildUpStart(lead: TimeInterval?, end: Date, now: Date) -> Date {
        guard let lead else { return now }
        return max(now, end.addingTimeInterval(-lead))
    }

    public var chimes: [Date] { ZenCurve.chimeTimes(start: start, end: end, steepness: steepness) }

    public func isFinished(now: Date) -> Bool { now >= end }

    /// 0...1 progress through the build-up.
    public func progress(now: Date) -> Double {
        let d = end.timeIntervalSince(start)
        guard d > 0 else { return 1 }
        return min(max(now.timeIntervalSince(start) / d, 0), 1)
    }
}
