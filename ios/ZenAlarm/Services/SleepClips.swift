import AVFoundation
import Foundation
import Observation
import SoundAnalysis
import ZenCore

/// A recorded sound. Its file is named by when it starts, so nothing else has to be saved about it.
struct SleepClip: Identifiable, Hashable, Sendable {
    let url: URL
    let start: Date
    var id: URL { url }

    init?(url: URL) {
        guard url.pathExtension == "m4a", let ms = Double(url.deletingPathExtension().lastPathComponent) else { return nil }
        self.url = url
        start = Date(timeIntervalSince1970: ms / 1000)
    }
}

/// The recorded sounds: a folder for each night, on this device only and left out of its backups.
enum SleepClips {
    static let keptFor: TimeInterval = 7 * 86_400
    static let folder = URL.applicationSupportDirectory.appending(path: "SleepClips", directoryHint: .isDirectory)

    static func folder(of night: UUID) -> URL { folder.appending(path: night.uuidString, directoryHint: .isDirectory) }

    static func clips(of night: UUID) -> [SleepClip] {
        ((try? FileManager.default.contentsOfDirectory(at: folder(of: night), includingPropertiesForKeys: nil)) ?? [])
            .compactMap(SleepClip.init).sorted { $0.start < $1.start }
    }

    static func save(_ clip: LoudMoments.Clip, rate: Double, night: UUID) throws {
        try FileManager.default.createDirectory(at: folder(of: night), withIntermediateDirectories: true)
        var root = folder, notBackedUp = URLResourceValues()
        notBackedUp.isExcludedFromBackup = true
        try root.setResourceValues(notBackedUp)

        // The encoder can only write a file of its own. Written again as one piece, the sound can be saved
        // while the phone is locked, and from then on it opens only when the phone is unlocked.
        let draft = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).m4a")
        defer { try? FileManager.default.removeItem(at: draft) }
        try encode(clip.sound, rate: rate, to: draft)
        let name = "\(Int(clip.start.timeIntervalSince1970 * 1000)).m4a"
        try Data(contentsOf: draft).write(to: folder(of: night).appending(path: name), options: .completeFileProtectionUnlessOpen)
    }

    /// About 6 KB a second, and 60 KB that iOS sets aside in every file.
    private static func encode(_ sound: [Float], rate: Double, to url: URL) throws {
        var settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1]
        if rate >= 32_000 { settings[AVEncoderBitRateKey] = 48_000 }
        let file = try AVAudioFile(forWriting: url, settings: settings)
        defer { file.close() }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(sound.count)),
              let channel = buffer.floatChannelData?[0] else { throw CocoaError(.fileWriteUnknown) }
        buffer.frameLength = AVAudioFrameCount(sound.count)
        sound.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: sound.count) }
        try file.write(from: buffer)
    }

    static func delete(night: UUID) { try? FileManager.default.removeItem(at: folder(of: night)) }

    /// Deletes what is over 7 days old, and everything from nights that are gone.
    static func prune(nights: Set<UUID>, now: Date) {
        for url in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
            guard let night = UUID(uuidString: url.lastPathComponent), nights.contains(night) else {
                try? FileManager.default.removeItem(at: url)
                continue
            }
            let all = clips(of: night), old = all.filter { now.timeIntervalSince($0.start) > keptFor }
            old.forEach { try? FileManager.default.removeItem(at: $0.url) }
            if old.count == all.count { delete(night: night) }
        }
    }

    /// The detector's best guess, asked when someone looks, because it may not answer while the phone is locked.
    static func sound(in clip: SleepClip) async -> String {
        final class Best: NSObject, SNResultsObserving, @unchecked Sendable {
            var match: SNClassification?
            func request(_ request: SNRequest, didProduce result: SNResult) {
                guard let top = (result as? SNClassificationResult)?.classifications.first else { return }
                if top.confidence > match?.confidence ?? 0 { match = top }
            }
        }
        let best = Best()
        if let analyzer = try? SNAudioFileAnalyzer(url: clip.url), let request = try? SNClassifySoundRequest(classifierIdentifier: .version1),
           (try? analyzer.add(request, withObserver: best)) != nil {
            _ = await analyzer.analyze()
        }
        guard let match = best.match, match.confidence > SleepMinute.snoreCutoff else { return "Not sure what this is" }
        return "Sounds like \(match.identifier.replacingOccurrences(of: "_", with: " ")), \(Int(match.confidence * 100))% sure"
    }
}

/// Records the loud moments of a night it was turned on for. Nothing else waits for it or depends on it.
final class ClipRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var night: UUID?
    private var moments = LoudMoments()
    private var rate = 48_000.0
    private var problem = false

    /// A sound couldn't be saved tonight.
    var failed: Bool { lock.withLock { problem } }

    func start(night: UUID) {
        lock.withLock { self.night = night; moments = LoudMoments(); problem = false }
    }

    func stop() {
        lock.withLock {
            save(moments.finish())
            night = nil
        }
    }

    func hear(_ second: [Float], loudness: Float, rate: Double) {
        lock.withLock {
            guard night != nil else { return }
            self.rate = rate
            save(moments.hear(second, loudness: loudness, at: Date()))
        }
    }

    private func save(_ clip: LoudMoments.Clip?) {
        guard let clip, let night else { return }
        do { try SleepClips.save(clip, rate: rate, night: night) } catch { problem = true }
    }
}

/// Plays one recorded sound at a time.
@MainActor
@Observable
final class ClipPlayer {
    static let shared = ClipPlayer()
    private(set) var playing: URL?
    private var player: AVAudioPlayer?
    private var end: Task<Void, Never>?

    /// Plays it, or stops it if it's the one playing.
    func toggle(_ clip: SleepClip) {
        let was = playing
        stop()
        guard was != clip.url else { return }
        // While a night is tracked, the microphone needs the audio session as it is.
        if !SleepTracker.shared.isRunning { try? AVAudioSession.sharedInstance().setCategory(.playback) }
        guard let player = try? AVAudioPlayer(contentsOf: clip.url), player.play() else { return }
        self.player = player
        playing = clip.url
        end = Task {
            try? await Task.sleep(for: .seconds(player.duration))
            if !Task.isCancelled { stop() }
        }
    }

    func stop() {
        end?.cancel()
        player?.stop()
        player = nil
        playing = nil
    }
}
