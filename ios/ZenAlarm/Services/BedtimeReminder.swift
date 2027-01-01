import Foundation
import UserNotifications
import ZenCore

/// A notification at bedtime with a "Start sleep" button, for alarms with smart wake. With its snooze on, a Snooze
/// button too, which brings it back later but never once its alarm has rung.
enum BedtimeReminder {
    static let startAction = "start-sleep"
    static let snoozeAction = "snooze"
    static let category = "bedtime"
    static let snoozeCategory = "bedtime-snooze"
    private static let prefix = "bedtime|"
    /// One at most: snoozing again replaces it.
    static let snoozedID = "bedtime-snoozed"
    /// Chimes may use 50 of the 64 notifications iOS keeps. The app refreshes these well before they run out.
    static let maxPending = 10

    static func registerButtons() {
        // iOS lets the microphone start only while the app is on screen, so the button opens it.
        let start = UNNotificationAction(identifier: startAction, title: "Start sleep", options: [.foreground])
        let snooze = UNNotificationAction(identifier: snoozeAction, title: "Snooze", options: [],
                                          icon: UNNotificationActionIcon(systemImageName: "zzz"))
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: category, actions: [start], intentIdentifiers: []),
            UNNotificationCategory(identifier: snoozeCategory, actions: [start, snooze], intentIdentifiers: []),
        ])
    }

    static func isReminder(_ response: UNNotificationResponse) -> Bool {
        [category, snoozeCategory].contains(response.notification.request.content.categoryIdentifier)
    }

    static func request(_ reminder: SmartWake.Reminder, id: String? = nil, calendar: Calendar) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Time for bed"
        content.body = "Start sleep, so smart wake can wake you in light sleep."
        content.sound = .default
        content.categoryIdentifier = category
        if let minutes = reminder.snooze, reminder.at.addingTimeInterval(Double(minutes) * 60) < reminder.ring {
            content.categoryIdentifier = snoozeCategory
            content.userInfo = ["minutes": minutes, "ring": reminder.ring.timeIntervalSince1970]
        }
        let when = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: reminder.at)
        return UNNotificationRequest(identifier: id ?? prefix + "\(Int(reminder.at.timeIntervalSince1970))", content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
    }

    /// The reminder again after its snooze, or nil when its alarm rings first.
    static func again(_ userInfo: [AnyHashable: Any], now: Date, calendar: Calendar) -> UNNotificationRequest? {
        guard let minutes = userInfo["minutes"] as? Int, let ring = userInfo["ring"] as? TimeInterval else { return nil }
        let reminder = SmartWake.Reminder(at: now.addingTimeInterval(Double(minutes) * 60), ring: Date(timeIntervalSince1970: ring), snooze: minutes)
        return reminder.at < reminder.ring ? request(reminder, id: snoozedID, calendar: calendar) : nil
    }

    @MainActor
    static func snooze(_ response: UNNotificationResponse) async {
        let model = AppModel.shared
        guard let request = again(response.notification.request.content.userInfo, now: Date(), calendar: model.calendar) else { return }
        try? await UNUserNotificationCenter.current().add(request)
        await model.sync()      // drops it again if its alarm was turned off since
    }

    @MainActor
    static func sync(model: AppModel, now: Date) {
        let center = UNUserNotificationCenter.current()
        let calendar = model.calendar, alarms = SleepTracker.shared.isRunning ? [] : model.state.alarms
        let reminders = SmartWake.bedtimeReminders(alarms: alarms, now: now, calendar: calendar).prefix(maxPending)
        center.getPendingNotificationRequests { pending in
            let old = pending.filter { request in
                guard request.identifier == snoozedID else { return request.identifier.hasPrefix(prefix) }
                let time = (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
                return !(time.map { SmartWake.snoozedReminderFits(at: $0, alarms: alarms, now: now, calendar: calendar) } ?? false)
            }
            center.removePendingNotificationRequests(withIdentifiers: old.map(\.identifier))
            for reminder in reminders { center.add(request(reminder, calendar: calendar)) }
        }
    }
}
