import Foundation
import Testing
@testable import ZenCore

struct LoudMomentsTests {
    private let midnight = Date(timeIntervalSinceReferenceDate: 820_000_000)

    /// Runs one loudness for each second. Every second of sound is its own number, so a clip shows what's in it.
    private func clips(_ loudness: [Float], finishing: Bool = false) -> [LoudMoments.Clip] {
        var moments = LoudMoments()
        var found = loudness.enumerated().compactMap { i, l in moments.hear([Float(i)], loudness: l, at: midnight + Double(i + 1)) }
        if finishing { found += [moments.finish()].compactMap { $0 } }
        return found
    }

    private func quiet(_ seconds: Int) -> [Float] { [Float](repeating: 1, count: seconds) }
    private func loud(_ seconds: Int) -> [Float] { [Float](repeating: 9, count: seconds) }

    @Test func aQuietNightHasNoClips() {
        #expect(clips(quiet(30_000), finishing: true).isEmpty)
        #expect(clips([Float](repeating: LoudMoments.louderThan, count: 1000)).isEmpty)
    }

    @Test func aClipHasTheSecondsBeforeAndEndsAfterQuiet() {
        let found = clips(quiet(10) + loud(2) + quiet(10))
        #expect(found == [.init(start: midnight + 8, sound: [8, 9, 10, 11, 12, 13, 14, 15])])
    }

    /// The gap between two snores doesn't cut them apart.
    @Test func aShortGapStaysInOneClip() {
        #expect(clips(quiet(5) + loud(1) + quiet(3) + loud(1) + quiet(9)).map(\.sound.count) == [11])
    }

    /// However loud and long the night, it stays far from a recording of all of it.
    @Test func aLoudNightIsNotRecordedWhole() {
        let found = clips(loud(12 * 3600))
        #expect(found.count == LoudMoments.most)
        #expect(found.allSatisfy { $0.sound.count <= LoudMoments.longest })
        for (a, b) in zip(found, found.dropFirst()) { #expect(b.start.timeIntervalSince(a.start) >= LoudMoments.apart) }
        // The clips reach into the morning rather than running out early.
        #expect(found.last!.start > midnight + 7.9 * 3600)
    }

    @Test func aNightThatEndsInAClipKeepsIt() {
        #expect(clips(quiet(3) + loud(2)).isEmpty)
        #expect(clips(quiet(3) + loud(2), finishing: true).map(\.sound) == [[1, 2, 3, 4]])
    }

    @Test func aSoundInTheFirstSecondIsNotLost() {
        #expect(clips(loud(1) + quiet(9)).first?.start == midnight)
    }
}
