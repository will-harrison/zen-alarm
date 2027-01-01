import AlarmKit
import AVFoundation
import Foundation
import Observation
import SoundAnalysis
import UIKit
import ZenCore

/// Collects per-second audio facts from the audio thread; drained once a minute.
final class Accumulator: @unchecked Sendable {
    private let lock = NSLock()
    private var rmsValues: [Float] = []
    private var snoreMatch: Double?
    private var breathing = false
    private var noiseFloor: Float = 1

    /// Returns how many times the room's quiet level it is.
    @discardableResult
    func addRMS(_ v: Float) -> Float {
        lock.lock(); defer { lock.unlock() }
        // No room is this silent: iOS sent nothing. As the quiet level it would make the next hour look loud.
        guard v > 0 else { return 0 }
        rmsValues.append(v)
        // Slowly rising minimum = the room's quiet level.
        noiseFloor = min(noiseFloor * 1.0005 + 1e-7, max(v, 1e-6))
        return v / noiseFloor
    }

    func mark(snoreMatch s: Double, breathing b: Bool) {
        lock.lock(); defer { lock.unlock() }
        snoreMatch = max(snoreMatch ?? 0, s)
        breathing = breathing || b
    }

    /// Nil when the microphone heard nothing at all, so a gap isn't taken for a quiet minute.
    func drain() -> SleepMinute? {
        lock.lock(); defer { lock.unlock() }
        defer { rmsValues.removeAll(keepingCapacity: true); snoreMatch = nil; breathing = false }
        guard !rmsValues.isEmpty else { return nil }
        let loud = rmsValues.filter { $0 > noiseFloor * 3 }.count
        return SleepMinute(start: Date().addingTimeInterval(-60), activity: Double(loud) / Double(rmsValues.count),
                           snoring: (snoreMatch ?? 0) > SleepMinute.snoreCutoff, breathingHeard: breathing, snoreMatch: snoreMatch)
    }
}

final class ClassifierObserver: NSObject, SNResultsObserving {
    let acc: Accumulator
    init(acc: Accumulator) { self.acc = acc }

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let r = result as? SNClassificationResult else { return }
        let breath = (r.classification(forIdentifier: "breathing")?.confidence ?? 0) > 0.5
        acc.mark(snoreMatch: r.classification(forIdentifier: "snoring")?.confidence ?? 0, breathing: breath)
    }
}

/// Overnight microphone tracking with smart wake. Audio is analyzed on the phone and discarded,
/// except short clips of loud moments on a night someone turned them on for.
@MainActor
@Observable
final class SleepTracker {
    static let shared = SleepTracker()

    private(set) var isRunning = false
    /// False while something else has the microphone, such as a call. The night goes on, but nothing is heard.
    private(set) var isListening = false
    private(set) var session: SleepSession?
    private(set) var smartWakeFired = false
    /// Loud moments are being recorded. Off again with every new night.
    private(set) var isRecording = false
    let recorder = ClipRecorder()
    var error: String?

    @ObservationIgnored private var engine = AVAudioEngine()
    private var analyzer: SNAudioStreamAnalyzer?
    private var observer: ClassifierObserver?
    let acc = Accumulator()
    private let analysisQueue = DispatchQueue(label: "zen.sleep.analysis")
    private var tick: Task<Void, Never>?
    /// What smart wake is waiting for, and the early alarm once it's set. The alarms themselves
    /// ring as they're set, whatever happens here.
    private var planID: UUID?
    private var earlyID: UUID?

    /// From the bedtime reminder or a shortcut: smart wake for the next alarm that has it on.
    func startFromOutside() async {
        AppModel.shared.tab = .sleep
        // They open the app, and the microphone can start only once it's on screen.
        for _ in 0..<50 where UIApplication.shared.applicationState != .active { try? await Task.sleep(for: .milliseconds(100)) }
        await start(plan: AppModel.shared.smartWakePlans.first)
    }

    func start(plan: SmartWakePlan?, recording: Bool = false) async {
        guard !isRunning else { return }
        error = nil
        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else { error = "Sleep didn't start: microphone access is off. Turn it on in Settings › ZenAlarm. Your alarms still ring when they're set."; return }
        guard !isRunning else { return }     // started twice while the question was up

        do { try listen() } catch {
            engine.inputNode.removeTap(onBus: 0)
            self.error = "Sleep didn't start: \(error.localizedDescription) Your alarms still ring when they're set."
            return
        }

        begin(plan: plan, recording: recording)
        await AppModel.shared.sync()   // hands Zen chimes to the in-app player

        tick = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                self.minuteTick()
            }
        }
    }

    private struct NoMicrophone: LocalizedError {
        var errorDescription: String? { "No microphone is available right now." }
    }

    private func listen() throws {
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker])
        try audio.setActive(true)

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        // During a call there can be no microphone at all. Going on without one ends the app, not only the night.
        guard format.sampleRate > 0, format.channelCount > 0 else { throw NoMicrophone() }
        let analyzer = SNAudioStreamAnalyzer(format: format)
        let observer = ClassifierObserver(acc: acc)
        try analyzer.add(SNClassifySoundRequest(classifierIdentifier: .version1), withObserver: observer)
        self.analyzer = analyzer
        self.observer = observer

        input.installTap(onBus: 0, bufferSize: 8192, format: format,
                         block: Self.makeTap(acc: acc, recorder: recorder, queue: analysisQueue, analyzer: analyzer,
                                             sampleRate: format.sampleRate))
        try engine.start()
    }

    // MARK: Losing the microphone

    /// A call or an alarm takes the microphone, and new headphones stop the engine. iOS starts neither again.
    private init() {
        func on(_ name: Notification.Name, _ then: @escaping @MainActor (SleepTracker, UInt?) async -> Void) {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                Task { @MainActor in if let self { await then(self, type) } }
            }
        }
        on(AVAudioSession.interruptionNotification) { tracker, type in
            if type == AVAudioSession.InterruptionType.began.rawValue { await tracker.lostMicrophone() } else { await tracker.listenAgain() }
        }
        on(.AVAudioEngineConfigurationChange) { tracker, _ in await tracker.listenAgain() }
        // In the background iOS can refuse, so it's tried again when the app is opened.
        on(UIApplication.didBecomeActiveNotification) { tracker, _ in await tracker.listenAgain() }
    }

    private func lostMicrophone() async {
        guard isRunning, isListening else { return }
        isListening = false
        ZenPlayer.shared.cancelAll()
        await AppModel.shared.sync()    // iOS may stop the app now, so chimes go back to notifications
    }

    private func listenAgain() async {
        guard isRunning else { return }
        if !engine.isRunning {
            engine.stop()
            engine = AVAudioEngine()    // the old one can keep the format of a microphone that's gone, which ends the app
            isListening = (try? listen()) != nil
        } else if isListening {
            return
        } else {
            isListening = true
        }
        await AppModel.shared.sync()
    }

    /// A night starts: what `start` does once the microphone is listening.
    func begin(plan: SmartWakePlan?, recording: Bool = false) {
        _ = acc.drain()     // what was left of the last night
        let s = SleepSession(start: Date(), smartWakeTarget: plan?.first, smartWakeWindow: plan?.window ?? 0)
        session = s
        AppModel.shared.keep(s)
        planID = plan?.id
        smartWakeFired = false
        isRunning = true
        isListening = true
        isRecording = recording
        if recording { recorder.start(night: s.id) }
    }

    /// Ends the recording, not the night.
    func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        recorder.stop()
        AppModel.shared.readClips()
    }

    /// Built outside the main actor: the tap runs on the audio thread.
    nonisolated static func makeTap(acc: Accumulator, recorder: ClipRecorder, queue: DispatchQueue,
                                    analyzer: SNAudioStreamAnalyzer, sampleRate: Double) -> AVAudioNodeTapBlock {
        var pending: [Float] = []
        let perSecond = max(Int(sampleRate), 1)
        return { buffer, time in
            if let ch = buffer.floatChannelData?[0] {
                pending.append(contentsOf: UnsafeBufferPointer(start: ch, count: Int(buffer.frameLength)))
                while pending.count >= perSecond {
                    let second = Array(pending.prefix(perSecond))
                    let sumSquares = second.reduce(Float(0)) { $0 + $1 * $1 }
                    let loudness = acc.addRMS(sqrt(sumSquares / Float(perSecond)))
                    queue.async { recorder.hear(second, loudness: loudness, rate: sampleRate) }
                    pending.removeFirst(perSecond)
                }
            }
            queue.async { analyzer.analyze(buffer, atAudioFramePosition: time.sampleTime) }
        }
    }

    func minuteTick() {
        guard var s = session else { return }
        if let minute = acc.drain() { s.minutes.append(minute) }
        if !smartWakeFired, let target = s.smartWakeTarget, Date() < target {
            // Follow alarms that were moved or turned off since. Once the first one rings, smart wake is over.
            let plan = AppModel.shared.smartWakePlans.first { $0.id == planID }
            s.smartWakeTarget = plan?.first
            s.smartWakeWindow = plan?.window ?? 0
        }
        session = s
        // iOS can close the app at any time. Every minute would write hundreds of megabytes a night.
        if s.minutes.count % 5 == 0 { AppModel.shared.keep(s) }
        if isRecording { AppModel.shared.readClips() }

        if !smartWakeFired, let target = s.smartWakeTarget,
           SmartWake.shouldWake(minutes: s.minutes, now: Date(), target: target, window: s.smartWakeWindow) {
            smartWakeFired = true
            Task { await self.fireSmartWake(target: target) }
        }
    }

    /// Light sleep detected inside the window: a short Zen build-up, then an early alarm.
    private func fireSmartWake(target: Date) async {
        let ring = SmartWake.ringTime(now: Date(), target: target)
        ZenPlayer.shared.buildUp(ending: ring)
        if ring < target { earlyID = try? await AlarmScheduler.shared.scheduleEarlyWake(at: ring) }
        session?.wokeAt = earlyID == nil ? target : ring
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
        if let id = earlyID { try? AlarmManager.shared.cancel(id: id) }
        earlyID = nil
        planID = nil
        isRunning = false
        isListening = false
        stopRecording()

        if var s = session {
            s.end = Date()
            AppModel.shared.keep(s)
        }
        session = nil
        await AppModel.shared.sync()   // chimes go back to notifications
    }
}

