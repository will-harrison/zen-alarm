import Foundation
import UserNotifications
import ZenCore

/// A notification at bedtime with a "Start sleep" button, for alarms with smart wake.
enum BedtimeReminder {
    static let startAction = "start-sleep"
    private static let category = "bedtime"
    private static let prefix = "bedtime|"
    /// Chimes may use 50 of the 64 notifications iOS keeps. The app refreshes these well before they run out.
    private static let maxPending = 10

    static func registerButton() {
        // iOS lets the microphone start only while the app is on screen, so the button opens it.
        let start = UNNotificationAction(identifier: startAction, title: "Start sleep", options: [.foreground])
        UNUserNotificationCenter.current().setNotificationCategories(
            [UNNotificationCategory(identifier: category, actions: [start], intentIdentifiers: [])])
    }

    static func isReminder(_ response: UNNotificationResponse) -> Bool {
        response.notification.request.content.categoryIdentifier == category
    }

    @MainActor
    static func sync(model: AppModel, now: Date) {
        let center = UNUserNotificationCenter.current()
        let calendar = model.calendar
        let times = SleepTracker.shared.isRunning ? [] :
            Array(SmartWake.bedtimeReminders(alarms: model.state.alarms, now: now, calendar: calendar).prefix(maxPending))
        center.getPendingNotificationRequests { pending in
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(prefix) })
            for time in times {
                let content = UNMutableNotificationContent()
                content.title = "Time for bed"
                content.body = "Start sleep, so smart wake can wake you in light sleep."
                content.sound = .default
                content.categoryIdentifier = category
                let when = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: time)
                center.add(UNNotificationRequest(identifier: prefix + "\(Int(time.timeIntervalSince1970))", content: content,
                                                 trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
            }
        }
    }
}
