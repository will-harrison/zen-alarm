// Swift Playgrounds stand-in for AlarmKit (iPad preview build only).
//
// Playgrounds can't add the alarm permission or the Live Activity extension,
// so this file provides the handful of AlarmKit types the app uses and rings
// alarms *inside the app* while it's open, with an in-app ringing screen.
// Nothing here rings when the app is closed. The real app uses real AlarmKit.

import AVFoundation
import CoreText
import Foundation
import Observation
import SwiftUI

protocol AlarmMetadata: Codable, Hashable, Sendable {}

struct AlarmButton {
    var text: LocalizedStringResource
    var textColor: Color
    var systemImageName: String
}

struct AlarmPresentation {
    struct Alert {
        enum SecondaryButtonBehavior { case countdown, custom }
        var title: LocalizedStringResource
        var secondaryButton: AlarmButton?
        var secondaryButtonBehavior: SecondaryButtonBehavior?
        init(title: LocalizedStringResource, secondaryButton: AlarmButton? = nil,
             secondaryButtonBehavior: SecondaryButtonBehavior? = nil) {
            self.title = title
            self.secondaryButton = secondaryButton
            self.secondaryButtonBehavior = secondaryButtonBehavior
        }
    }
    struct Countdown { var title: LocalizedStringResource; var pauseButton: AlarmButton? }
    struct Paused { var title: LocalizedStringResource; var resumeButton: AlarmButton? }

    var alert: Alert
    var countdown: Countdown?
    var paused: Paused?
}

struct AlarmAttributes<Metadata: AlarmMetadata> {
    var presentation: AlarmPresentation
    var metadata: Metadata?
    var tintColor: Color
}

enum AlertSound { case `default`, named(String) }

/// Stands in for AlarmKit's stop / snooze intents.
protocol ShimIntent { func run() async }

struct Alarm: Identifiable {
    enum State: Equatable { case scheduled, countdown, paused, alerting }

    enum Schedule {
        struct Relative {
            struct Time { var hour: Int; var minute: Int }
            enum Recurrence { case never, weekly([Locale.Weekday]) }
            var time: Time
            var repeats: Recurrence
        }
        case fixed(Date)
        case relative(Relative)
    }

    struct CountdownDuration {
        var preAlert: TimeInterval?
        var postAlert: TimeInterval?
    }

    let id: UUID
    var state: State
}

@MainActor
final class AlarmManager {
    static let shared = AlarmManager()

    enum AuthorizationState { case notDetermined, denied, authorized }

    struct AlarmConfiguration<Metadata: AlarmMetadata> {
        var countdownDuration: Alarm.CountdownDuration?
        var schedule: Alarm.Schedule?
        var attributes: AlarmAttributes<Metadata>
        var stopIntent: ShimIntent?
        var secondaryIntent: ShimIntent?
        var sound: AlertSound
        init(countdownDuration: Alarm.CountdownDuration? = nil, schedule: Alarm.Schedule? = nil,
             attributes: AlarmAttributes<Metadata>, stopIntent: ShimIntent? = nil,
             secondaryIntent: ShimIntent? = nil, sound: AlertSound = .default) {
            self.countdownDuration = countdownDuration
            self.schedule = schedule
            self.attributes = attributes
            self.stopIntent = stopIntent
            self.secondaryIntent = secondaryIntent
            self.sound = sound
        }
    }

    fileprivate struct Entry {
        var alarm: Alarm
        var title: String
        var schedule: Alarm.Schedule?
        var preAlert: TimeInterval?
        var postAlert: TimeInterval?
        var fireAt: Date?            // next ring
        var pausedRemaining: TimeInterval?
        var stopIntent: ShimIntent?
        var secondaryIntent: ShimIntent?
        var hasSnooze: Bool
    }

    private var entries: [UUID: Entry] = [:]
    private var listeners: [AsyncStream<[Alarm]>.Continuation] = []
    private var ticker: Task<Void, Never>?

    let authorizationState: AuthorizationState = .authorized

    var alarms: [Alarm] { get throws { entries.values.map(\.alarm) } }

    var alarmUpdates: AsyncStream<[Alarm]> {
        AsyncStream { c in
            listeners.append(c)
            c.yield(entries.values.map(\.alarm))
        }
    }

    var authorizationUpdates: AsyncStream<AuthorizationState> {
        AsyncStream { c in c.yield(.authorized) }
    }

    func requestAuthorization() async throws -> AuthorizationState { .authorized }

    @discardableResult
    func schedule<M>(id: UUID, configuration c: AlarmConfiguration<M>) async throws -> Alarm {
        let isTimer = c.schedule == nil
        var e = Entry(alarm: Alarm(id: id, state: isTimer ? .countdown : .scheduled),
                      title: String(localized: c.attributes.presentation.alert.title),
                      schedule: c.schedule, preAlert: c.countdownDuration?.preAlert,
                      postAlert: c.countdownDuration?.postAlert, fireAt: nil, pausedRemaining: nil,
                      stopIntent: c.stopIntent, secondaryIntent: c.secondaryIntent,
                      hasSnooze: c.attributes.presentation.alert.secondaryButton != nil)
        e.fireAt = isTimer ? Date().addingTimeInterval(e.preAlert ?? 0) : Self.nextFire(c.schedule, after: Date())
        entries[id] = e
        startTicker()
        publish()
        return e.alarm
    }

    func cancel(id: UUID) throws {
        entries[id] = nil
        ShimRinger.shared.dismiss(id)
        publish()
    }

    /// Stop: ends a ring or a snooze. Repeating alarms go back to waiting for the next time.
    func stop(id: UUID) throws {
        guard var e = entries[id] else { return }
        ShimRinger.shared.dismiss(id)
        if case .relative(let r) = e.schedule, case .weekly = r.repeats {
            e.alarm.state = .scheduled
            e.fireAt = Self.nextFire(e.schedule, after: Date().addingTimeInterval(60))
            entries[id] = e
        } else {
            entries[id] = nil
        }
        publish()
    }

    /// Snooze: counts down `postAlert`, then rings again.
    func countdown(id: UUID) throws {
        guard var e = entries[id] else { return }
        ShimRinger.shared.dismiss(id)
        e.alarm.state = .countdown
        e.fireAt = Date().addingTimeInterval(e.postAlert ?? 540)
        entries[id] = e
        publish()
    }

    func pause(id: UUID) throws {
        guard var e = entries[id], let fire = e.fireAt else { return }
        e.pausedRemaining = fire.timeIntervalSinceNow
        e.alarm.state = .paused
        e.fireAt = nil
        entries[id] = e
        publish()
    }

    func resume(id: UUID) throws {
        guard var e = entries[id], let left = e.pausedRemaining else { return }
        e.fireAt = Date().addingTimeInterval(left)
        e.pausedRemaining = nil
        e.alarm.state = .countdown
        entries[id] = e
        publish()
    }

    // MARK: Ringing while the app is open

    private func startTicker() {
        guard ticker == nil else { return }
        ticker = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self.tick()
            }
        }
    }

    private func tick() {
        let now = Date()
        for (id, e) in entries where e.alarm.state != .alerting && e.alarm.state != .paused {
            guard let fire = e.fireAt, fire <= now else { continue }
            var ringing = e
            ringing.alarm.state = .alerting
            entries[id] = ringing
            ShimRinger.shared.ring(ShimRinger.Ring(id: id, title: e.title, hasSnooze: e.hasSnooze,
                                                   stop: e.stopIntent, snooze: e.secondaryIntent))
            publish()
        }
    }

    private func publish() {
        let list = entries.values.map(\.alarm)
        listeners.forEach { $0.yield(list) }
    }

    private static func nextFire(_ schedule: Alarm.Schedule?, after now: Date) -> Date? {
        switch schedule {
        case .fixed(let d): return d
        case .relative(let r):
            let cal = Calendar.current
            let days: [Locale.Weekday]
            switch r.repeats {
            case .never: days = []
            case .weekly(let w): days = w
            }
            let order: [Locale.Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
            for offset in 0...7 {
                guard let day = cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: now)),
                      let fire = cal.date(bySettingHour: r.time.hour, minute: r.time.minute, second: 0, of: day),
                      fire > now else { continue }
                let wd = order[cal.component(.weekday, from: day) - 1]
                if days.isEmpty || days.contains(wd) { return fire }
            }
            return nil
        case nil: return nil
        }
    }
}

/// The in-app ringing screen: same layout for alarms and timers,
/// Snooze (orange, left) and Stop (red, right), both buttons.
@MainActor
@Observable
final class ShimRinger {
    static let shared = ShimRinger()

    struct Ring: Identifiable {
        let id: UUID
        let title: String
        let hasSnooze: Bool
        let stop: ShimIntent?
        let snooze: ShimIntent?
    }

    private(set) var current: Ring?
    private var player: AVAudioPlayer?

    func ring(_ r: Ring) {
        current = r
        if player == nil, let url = Bundle.module.url(forResource: "zen-chime", withExtension: "wav") {
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            try? AVAudioSession.sharedInstance().setActive(true)
            player = try? AVAudioPlayer(contentsOf: url)
            player?.numberOfLoops = -1
        }
        player?.play()
    }

    func dismiss(_ id: UUID) {
        guard current?.id == id else { return }
        current = nil
        player?.stop()
    }

    func tapStop() {
        guard let r = current else { return }
        try? AlarmManager.shared.stop(id: r.id)
        Task { await r.stop?.run() }
    }

    func tapSnooze() {
        guard let r = current else { return }
        try? AlarmManager.shared.countdown(id: r.id)
        Task { await r.snooze?.run() }
    }
}

struct ShimRingOverlay: View {
    @State private var ringer = ShimRinger.shared

    var body: some View {
        if let r = ringer.current {
            ZStack {
                ZenStyle.background.ignoresSafeArea()
                VStack(spacing: 24) {
                    Spacer()
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        Text(ctx.date.formatted(date: .omitted, time: .shortened))
                            .font(.zenMono(size: 72, relativeTo: .largeTitle))
                    }
                    Text(r.title).font(.zen(.title2))
                    Spacer()
                    HStack(spacing: 16) {
                        if r.hasSnooze {
                            Button { ringer.tapSnooze() } label: {
                                Label("Snooze", systemImage: "zzz").frame(maxWidth: .infinity, minHeight: 72)
                            }
                            .buttonStyle(.borderedProminent).tint(ZenStyle.snoozeColor)
                        } else {
                            Color.clear.frame(maxWidth: .infinity, minHeight: 72)
                        }
                        Button { ringer.tapStop() } label: {
                            Label("Stop", systemImage: "stop.fill").frame(maxWidth: .infinity, minHeight: 72)
                        }
                        .buttonStyle(.borderedProminent).tint(ZenStyle.stopColor)
                    }
                    .font(.zen(.title3, semibold: true))
                    .padding(24)
                    Text("iPad preview: alarms only ring while this app is open.")
                        .font(.zen(.footnote)).foregroundStyle(.secondary).padding(.bottom)
                }
            }
            .transition(.opacity)
        }
    }
}

/// Playgrounds has no UIAppFonts: register the bundled fonts at launch.
enum ShimFonts {
    static func register() {
        let urls = Bundle.module.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        for url in urls { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
    }
}
