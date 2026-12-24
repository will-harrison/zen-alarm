import AlarmKit
import AVFoundation
import Foundation
import Observation
import SoundAnalysis
import ZenCore

/// Collects per-second audio facts from the audio thread; drained once a minute.
private final class Accumulator: @unchecked Sendable {
    private let lock = NSLock()
    private var rmsValues: [Float] = []
    private var snoring = false
    private var breathing = false
    private var noiseFloor: Float = 1

    func addRMS(_ v: Float) {
        lock.lock(); defer { lock.unlock() }
        rmsValues.append(v)
        // Slowly rising minimum = the room's quiet level.
        noiseFloor = min(noiseFloor * 1.0005 + 1e-7, max(v, 1e-6))
    }

    func mark(snoring s: Bool, breathing b: Bool) {
        lock.lock(); defer { lock.unlock() }
        snoring = snoring || s
        breathing = breathing || b
    }

    func drain() -> (activity: Double, snoring: Bool, breathing: Bool) {
        lock.lock(); defer { lock.unlock() }
        let loud = rmsValues.filter { $0 > noiseFloor * 3 }.count
        let activity = rmsValues.isEmpty ? 0 : Double(loud) / Double(rmsValues.count)
        let result = (activity, snoring, breathing)
        rmsValues.removeAll(keepingCapacity: true)
        snoring = false
        breathing = false
        return result
    }
}

private final class ClassifierObserver: NSObject, SNResultsObserving {
    let acc: Accumulator
    init(acc: Accumulator) { self.acc = acc }

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let r = result as? SNClassificationResult else { return }
        let snore = (r.classification(forIdentifier: "snoring")?.confidence ?? 0) > 0.6
        let breath = (r.classification(forIdentifier: "breathing")?.confidence ?? 0) > 0.5
        acc.mark(snoring: snore, breathing: breath)
    }
}

/// Overnight microphone tracking with smart wake. Audio is analyzed on the
/// phone and discarded; nothing is recorded to disk.
@MainActor
@Observable
final class SleepTracker {
    static let shared = SleepTracker()

    private(set) var isRunning = false
    private(set) var session: SleepSession?
    private(set) var smartWakeFired = false
    var error: String?

    private let engine = AVAudioEngine()
    private var analyzer: SNAudioStreamAnalyzer?
    private var observer: ClassifierObserver?
    private let acc = Accumulator()
    private let analysisQueue = DispatchQueue(label: "zen.sleep.analysis")
    private var tick: Task<Void, Never>?
    private var backstopID: UUID?

    func start(target: Date?, window: TimeInterval) async {
        guard !isRunning else { return }
        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else { error = "Microphone access is off. Turn it on in Settings › ZenAlarm."; return }

        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker])
            try audio.setActive(true)

            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            let analyzer = SNAudioStreamAnalyzer(format: format)
            let observer = ClassifierObserver(acc: acc)
            try analyzer.add(SNClassifySoundRequest(classifierIdentifier: .version1), withObserver: observer)
            self.analyzer = analyzer
            self.observer = observer

            input.installTap(onBus: 0, bufferSize: 8192, format: format,
                             block: Self.makeTap(acc: acc, queue: analysisQueue, analyzer: analyzer,
                                                 sampleRate: format.sampleRate))
            try engine.start()
        } catch {
            self.error = "Couldn't start the microphone: \(error.localizedDescription)"
            return
        }

        session = SleepSession(start: Date(), smartWakeTarget: target, smartWakeWindow: window)
        smartWakeFired = false
        isRunning = true

        if let target {
            backstopID = try? await AlarmScheduler.shared.scheduleOneOff(at: target, label: "Wake up")
        }
        await AppModel.shared.sync()   // hands Zen chimes to the in-app player

        tick = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                self.minuteTick()
            }
        }
    }

    /// Built outside the main actor: the tap runs on the audio thread.
    nonisolated private static func makeTap(acc: Accumulator, queue: DispatchQueue,
                                            analyzer: SNAudioStreamAnalyzer,
                                            sampleRate: Double) -> AVAudioNodeTapBlock {
        var pending: [Float] = []
        let perSecond = max(Int(sampleRate), 1)
        return { buffer, time in
            if let ch = buffer.floatChannelData?[0] {
                pending.append(contentsOf: UnsafeBufferPointer(start: ch, count: Int(buffer.frameLength)))
                while pending.count >= perSecond {
                    let sumSquares = pending.prefix(perSecond).reduce(Float(0)) { $0 + $1 * $1 }
                    acc.addRMS(sqrt(sumSquares / Float(perSecond)))
                    pending.removeFirst(perSecond)
                }
            }
            queue.async { analyzer.analyze(buffer, atAudioFramePosition: time.sampleTime) }
        }
    }

    private func minuteTick() {
        guard var s = session else { return }
        let d = acc.drain()
        s.minutes.append(SleepMinute(start: Date().addingTimeInterval(-60), activity: d.activity,
                                     snoring: d.snoring, breathingHeard: d.breathing))
        session = s

        if !smartWakeFired, let target = s.smartWakeTarget,
           SmartWake.shouldWake(minutes: s.minutes, now: Date(), target: target, window: s.smartWakeWindow) {
            smartWakeFired = true
            Task { await self.fireSmartWake(target: target) }
        }
    }

    /// Light sleep detected inside the window: a short Zen build-up, then a real alarm.
    /// The alarm at the target is dropped only once an earlier one is really scheduled.
    private func fireSmartWake(target: Date) async {
        let ring = SmartWake.ringTime(now: Date(), target: target)
        ZenPlayer.shared.buildUp(ending: ring)
        if ring < target,
           let id = try? await AlarmScheduler.shared.scheduleOneOff(at: ring, label: "Wake up · light sleep") {
            if let old = backstopID { try? AlarmManager.shared.cancel(id: old) }
            backstopID = id
            session?.wokeAt = ring
        } else {
            session?.wokeAt = target
        }
    }

    func stop() async {
        guard isRunning else { return }
        tick?.cancel()
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        analyzer = nil
        observer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        ZenPlayer.shared.cancelAll()
        if let id = backstopID { try? AlarmManager.shared.cancel(id: id) }
        backstopID = nil
        isRunning = false

        if var s = session {
            s.end = Date()
            let model = AppModel.shared
            model.state.sleepSessions.insert(s, at: 0)
            model.state.sleepSessions = Array(model.state.sleepSessions.prefix(30))
            model.save()
        }
        session = nil
        await AppModel.shared.sync()   // chimes go back to notifications
    }
}

