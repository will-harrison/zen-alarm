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

    static func request(_ chime: ZenChime, calendar: Calendar) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = chime.title(calendar: calendar)
        content.body = "Zen chime · " + chime.label
        content.sound = UNNotificationSound(named: UNNotificationSoundName("zen-strike.wav"))
        content.interruptionLevel = .active
        let when = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: chime.at)
        return UNNotificationRequest(identifier: prefix + "\(Int(chime.at.timeIntervalSince1970))" + suffix(chime.ring), content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
    }

    private static func suffix(_ ring: Date) -> String { "|\(Int(ring.timeIntervalSince1970))" }

    /// A chime's notice for a ring that has passed, moved or been turned off.
    static func isOutdated(_ identifier: String, rings: Set<Date>) -> Bool {
        identifier.hasPrefix(prefix) && !rings.contains { identifier.hasSuffix(suffix($0)) }
    }

    @MainActor
    static func sync(model: AppModel, now: Date) {
        let center = UNUserNotificationCenter.current()
        let calendar = model.calendar
        let all = ZenChime.all(alarms: model.state.alarms, timers: model.state.activeTimers, now: now, calendar: calendar)
        let rings = Set(all.map(\.ring))
        let chimes = all.filter { $0.at > now && $0.at.timeIntervalSince(now) < lookahead }

        // While sleep tracking listens, the app plays chimes itself (through silent mode).
        let appPlaysChimes = SleepTracker.shared.isListening
        if appPlaysChimes { ZenPlayer.shared.schedule(chimes.map(\.at)) }

        center.getDeliveredNotifications { delivered in
            center.removeDeliveredNotifications(withIdentifiers: delivered.map(\.request.identifier).filter { isOutdated($0, rings: rings) })
        }
        center.getPendingNotificationRequests { pending in
            let old = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: old)
            guard !appPlaysChimes else { return }
            for chime in chimes.prefix(maxPending) { center.add(request(chime, calendar: calendar)) }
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
