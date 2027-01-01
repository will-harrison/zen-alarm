import AVFoundation
import Foundation
import SoundAnalysis
import Testing
@testable import ZenAlarm
import ZenCore

/// One tracker and one saved file, so one test at a time.
@MainActor
@Suite(.serialized)
final class SleepTrackerTests {
    private let tracker = SleepTracker.shared
    private let model = AppModel.shared
    private let before = AppModel.shared.state.sleepSessions
    private let file = StateFile(url: .applicationSupportDirectory.appending(path: "zenalarm-state.json"))

    init() { model.state.sleepSessions = [] }

    private func finish() async {
        await tracker.stop()
        model.state.sleepSessions = before
        model.save()
    }

    @Test func aNightThatWasNotCheckedForSnoringSaysSo() throws {
        let old = SleepScreenTests.night(daysAgo: 0, start: 1, hours: 2, checked: false)
        #expect(NightCard.snoring(old).contains("isn't known"))
        var part = SleepScreenTests.night(daysAgo: 0, start: 1, hours: 2)
        for i in 0..<30 { part.minutes[i].snoreMatch = nil }
        #expect(NightCard.snoring(part) == "0 snoring episodes · closest match 7% · not checked for 30 min")
    }

    /// A call can take the microphone away. That's a gap in the night, not quiet minutes.
    @Test func timeNotHeardIsNotAQuietMinute() async throws {
        tracker.begin(plan: nil)
        tracker.minuteTick()
        #expect(tracker.session?.minutes.isEmpty == true)
        tracker.acc.addRMS(0.01)
        tracker.minuteTick()
        #expect(tracker.session?.minutes.count == 1)
        await finish()
    }

    /// iOS can end the app at any moment of the night. Whatever was heard by then has to be in the file.
    @Test func aNightThatIsNeverStoppedIsStillSaved() async throws {
        tracker.begin(plan: nil)
        let id = try #require(tracker.session?.id)
        for _ in 0..<5 {
            tracker.acc.addRMS(0.01)
            tracker.minuteTick()
        }
        let cut = try file.load().sleepSessions
        #expect(cut.map(\.id) == [id])
        #expect(cut.first?.minutes.count == 5)
        #expect(cut.first?.end == nil)

        // Stopped after all, it's the same night, not a second one.
        await tracker.stop()
        let whole = try file.load().sleepSessions
        #expect(whole.map(\.id) == [id])
        #expect(whole.first?.end != nil)
        await finish()
    }

    /// Since iOS 18 Apple's sound detector stops when the phone locks unless the app has this mode too.
    /// Only a real iPhone stops it, so this can only check that the mode is asked for (D49).
    @Test func snoringCanBeHeardWhileThePhoneIsLocked() {
        let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] ?? []
        #expect(modes.contains("audio") && modes.contains("processing"), "\(modes)")
    }

    // MARK: Snoring and rustling

    /// Plays a sound through what the microphone feeds, at a level in decibels, and ends the minute.
    private func minute(of sound: [Float], db: Double) throws -> SleepMinute {
        let rate = Sound.rate, format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        let analyzer = SNAudioStreamAnalyzer(format: format), observer = ClassifierObserver(acc: tracker.acc)
        try analyzer.add(SNClassifySoundRequest(classifierIdentifier: .version1), withObserver: observer)
        let queue = DispatchQueue(label: "test")
        let tap = SleepTracker.makeTap(acc: tracker.acc, queue: queue, analyzer: analyzer, sampleRate: rate)
        let gain = Float(pow(10, db / 20))
        for start in stride(from: 0, to: sound.count, by: 8192) {
            let part = sound[start..<min(start + 8192, sound.count)]
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192))
            buffer.frameLength = AVAudioFrameCount(part.count)
            for (i, value) in part.enumerated() { buffer.floatChannelData![0][i] = value * gain }
            tap(buffer, AVAudioTime(sampleTime: AVAudioFramePosition(start), atRate: rate))
        }
        queue.sync { analyzer.completeAnalysis() }
        tracker.minuteTick()
        return try #require(tracker.session?.minutes.last)
    }

    /// From close by to very faint. Both sounds are loud against the quiet before them, so loudness can't tell them apart.
    @Test(arguments: [0.0, -20, -40]) func snoringCountsAndRustlingDoesNot(db: Double) async throws {
        tracker.begin(plan: nil)
        let snore = try minute(of: Sound.snoring(), db: db)
        #expect(snore.snoring)
        #expect(snore.activity > 0.15)
        let rustle = try minute(of: Sound.rustling(), db: db)
        #expect(!rustle.snoring)
        #expect(rustle.activity > 0.15)
        #expect(tracker.session?.snoreEpisodes.count == 1)
        await finish()
    }

    // MARK: Deleting recorded sounds

    private func files() -> [String] { (try? FileManager.default.subpathsOfDirectory(atPath: SleepClips.folder.path)) ?? [] }

    @Test func soundsAreDeletedAfterSevenDaysAndWithTheirNight() async throws {
        let kept = UUID(), gone = UUID(), now = Date()
        for (night, days) in [(kept, 1.0), (kept, 6.9), (kept, 7.1), (gone, 1)] {
            let folder = SleepClips.folder(of: night), start = now - days * 86_400
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data([1]).write(to: folder.appending(path: "\(Int(start.timeIntervalSince1970 * 1000)).m4a"))
        }
        SleepClips.prune(nights: [kept], now: now)
        #expect(SleepClips.clips(of: kept).count == 2)
        #expect(!FileManager.default.fileExists(atPath: SleepClips.folder(of: gone).path))
        SleepClips.prune(nights: [kept], now: now + 8 * 86_400)
        #expect(files().isEmpty)
        await finish()
    }
}

/// Sounds made from numbers, so no recording of anyone is needed. Always the same ones.
enum Sound {
    static let rate = 48_000.0
    private struct Noise: RandomNumberGenerator {
        var state: UInt64 = 0x2545F4914F6CDD1D
        mutating func next() -> UInt64 { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state }
    }

    /// Breathing in for 1.4 of every 4 seconds: air fluttering 90 times a second through a throat.
    static func snoring() -> [Float] {
        var noise = Noise(), phase = 0.0
        var throat = [(300.0, 100.0, 1.0), (800, 200, 0.9), (1600, 300, 0.7), (2800, 500, 0.5)].map { pitch, width, level in
            let r = exp(-.pi * width / rate)
            return (a: 2 * r * cos(2 * .pi * pitch / rate), b: -r * r, gain: (1 - r) * level, y1: 0.0, y2: 0.0)
        }
        return leveled((0..<Int(16 * rate)).map { i in
            let t = (Double(i) / rate).truncatingRemainder(dividingBy: 4) / 1.4
            let breath = t < 1 ? pow(sin(.pi * t), 0.7) : 0
            phase += 90 * (1 + 0.15 * sin(2 * .pi * t) + 0.1 * Double.random(in: -1...1, using: &noise)) / rate
            let flap = phase >= 1 ? 60.0 : 0
            if phase >= 1 { phase -= 1 }
            let air = breath * (0.2 * flap + 1.6 * Double.random(in: -1...1, using: &noise) * pow(1 - phase, 3))
            var out = 0.0
            for k in throat.indices {
                let y = throat[k].gain * air + throat[k].a * throat[k].y1 + throat[k].b * throat[k].y2
                throat[k].y2 = throat[k].y1
                throat[k].y1 = y
                out += y
            }
            return out
        })
    }

    /// Sheets: short crackles of hiss at uneven moments, after 2 quiet seconds.
    static func rustling() -> [Float] {
        var noise = Noise(), level = 0.0, last = 0.0, out = 0.0
        return leveled((0..<Int(16 * rate)).map { i in
            if i > Int(2 * rate), Double.random(in: 0...1, using: &noise) < 12 / rate { level = Double.random(in: 0.2...1, using: &noise) }
            level *= 0.9997
            let hiss = Double.random(in: -1...1, using: &noise) * level
            out = 0.85 * (out + hiss - last)
            last = hiss
            return out
        })
    }

    /// At the same loudness, over the faint hiss of a quiet room.
    private static func leveled(_ sound: [Double]) -> [Float] {
        var noise = Noise()
        let peak = sound.map(abs).max() ?? 1
        return sound.map { Float($0 / peak * 0.7 + 0.0005 * Double.random(in: -1...1, using: &noise)) }
    }
}
