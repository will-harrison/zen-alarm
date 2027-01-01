import Foundation

/// Picks the loud moments out of a night, a second of sound at a time. It keeps at most
/// `longest` seconds, so a whole night can't be recorded by accident.
public struct LoudMoments: Sendable {
    public struct Clip: Equatable, Sendable {
        public var start: Date
        public var sound: [Float]

        public init(start: Date, sound: [Float]) { self.start = start; self.sound = sound }
    }

    /// Times the room's quiet level. The graph counts noise from 3 times, so not every bar has a sound.
    public static let louderThan: Float = 5
    /// Seconds kept from before it got loud, seconds of quiet that end a clip, and the longest one.
    public static let lead = 2, tail = 4, longest = 20
    /// From one start to the next, so snoring all night doesn't use up the clips by midnight.
    public static let apart: TimeInterval = 120
    public static let most = 240

    private var recent: [[Float]] = []
    private var open: [[Float]] = []
    private var start = Date.distantPast
    private var quiet = 0
    private var count = 0

    public init() {}

    /// Takes the second of sound that ended at `now`. Returns a clip when one is complete.
    public mutating func hear(_ second: [Float], loudness: Float, at now: Date) -> Clip? {
        if open.isEmpty {
            recent = Array((recent + [second]).suffix(Self.lead + 1))
            let begins = now.addingTimeInterval(-Double(recent.count))
            guard loudness > Self.louderThan, count < Self.most, begins.timeIntervalSince(start) >= Self.apart else { return nil }
            open = recent
            recent = []
            start = begins
            quiet = 0
            return nil
        }
        open.append(second)
        quiet = loudness > Self.louderThan ? 0 : quiet + 1
        return quiet >= Self.tail || open.count >= Self.longest ? finish() : nil
    }

    /// The clip so far, when the night ends in the middle of one.
    public mutating func finish() -> Clip? {
        guard !open.isEmpty else { return nil }
        defer { open = [] }
        count += 1
        return Clip(start: start, sound: open.flatMap { $0 })
    }
}
