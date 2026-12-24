import AVFoundation
import BackgroundTasks
import Foundation
import SwiftUI
import UserNotifications
import ZenCore

/// Zen build-up chimes delivered as notifications while the app isn't running.
/// (Notifications respect the silent switch; the alarm at the end does not.)
enum ChimeNotifications {
    static let prefix = "zen-chime|"
    static let lookahead: TimeInterval = 48 * 3600
    static let maxPending = 50   // iOS keeps at most 64 pending notifications per app

    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    @MainActor
    static func sync(model: AppModel, now: Date) {
        let center = UNUserNotificationCenter.current()
        var chimes: [(Date, String)] = []

        // While sleep tracking runs, the app plays chimes itself (through silent mode).
        let appPlaysChimes = SleepTracker.shared.isRunning

        for alarm in model.state.alarms {
            guard let zen = alarm.zen,
                  let ring = Planner.nextRing(of: alarm, after: now, calendar: model.calendar),
                  ring.timeIntervalSince(now) < lookahead else { continue }
            let start = ring.addingTimeInterval(-Double(zen.minutes) * 60)
            for t in ZenCurve.chimeTimes(start: start, end: ring, steepness: zen.steepness) where t > now {
                chimes.append((t, alarm.displayLabel))
            }
        }
        for timer in model.state.activeTimers where timer.pausedAt == nil {
            for t in timer.chimes(at: now) where t > now && t.timeIntervalSince(now) < lookahead {
                chimes.append((t, timer.label.isEmpty ? "Timer" : timer.label))
            }
        }

        if appPlaysChimes { ZenPlayer.shared.schedule(chimes.map(\.0)) }
        let upcoming = Array(chimes.sorted(by: { $0.0 < $1.0 }).prefix(maxPending))

        center.getPendingNotificationRequests { pending in
            let old = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: old)
            guard !appPlaysChimes else { return }
            for (date, label) in upcoming {
                let content = UNMutableNotificationContent()
                content.title = label
                content.body = "Zen chime · rings " + date.formatted(date: .omitted, time: .shortened)
                content.sound = UNNotificationSound(named: UNNotificationSoundName("zen-strike.wav"))
                content.interruptionLevel = .active
                let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
                let request = UNNotificationRequest(
                    identifier: prefix + "\(Int(date.timeIntervalSince1970))",
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
                center.add(request)
            }
        }
    }
}

/// Plays chime strikes in-app. During sleep tracking they sound even with the
/// ring/silent switch on silent; otherwise they follow the switch, like the
/// notification chimes, and leave other audio playing.
@MainActor
final class ZenPlayer {
    static let shared = ZenPlayer()
    private var player: AVAudioPlayer?
    private var tasks: [Task<Void, Never>] = []

    func strike() {
        guard let url = Bundle.main.url(forResource: "zen-strike", withExtension: "wav") else { return }
        if !SleepTracker.shared.isRunning { try? AVAudioSession.sharedInstance().setCategory(.ambient) }
        if player == nil { player = try? AVAudioPlayer(contentsOf: url) }
        player?.currentTime = 0
        player?.play()
    }

    func schedule(_ times: [Date]) {
        cancelAll()
        for t in times where t > Date() {
            tasks.append(Task { @MainActor in
                let delay = t.timeIntervalSinceNow
                if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
                if !Task.isCancelled { self.strike() }
            })
        }
    }

    /// A short build-up ending at `end` (used by smart wake).
    func buildUp(ending end: Date) {
        schedule(ZenCurve.chimeTimes(start: Date(), end: end))
    }

    func cancelAll() {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
    }
}

enum BackgroundRefresh {
    static let id = "com.willharrison.zenalarm.refresh"

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = Date().addingTimeInterval(6 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }
}
