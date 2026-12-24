import Foundation
import UserNotifications
import ZenCore

/// The evening before a holiday, asks which of the next day's alarms to skip.
enum HolidayReminder {
    private static let prefix = "holiday|"
    /// With Zen chimes and bedtime reminders, this stays under the 64 notifications iOS keeps.
    static let maxPending = 3

    static func identifier(for day: DayKey) -> String { prefix + day.description }

    /// The holiday a tapped notification asked about, or nil when it's another kind.
    static func day(from identifier: String) -> DayKey? {
        guard identifier.hasPrefix(prefix) else { return nil }
        let parts = identifier.dropFirst(prefix.count).split(separator: "-").compactMap { Int($0) }
        return parts.count == 3 ? DayKey(year: parts[0], month: parts[1], day: parts[2]) : nil
    }

    @MainActor
    static func sync(model: AppModel, now: Date) {
        let center = UNUserNotificationCenter.current()
        let calendar = model.calendar
        let reminders = model.asksBeforeHolidays
            ? Holidays.reminders(alarms: model.state.alarms, now: now, calendar: calendar).prefix(maxPending) : []
        center.getPendingNotificationRequests { pending in
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(prefix) })
            for reminder in reminders {
                let content = UNMutableNotificationContent()
                content.title = "Tomorrow: \(reminder.name)"
                content.body = reminder.alarms == 1 ? "Skip your alarm? It's set to ring. Tap to choose."
                    : "Skip your alarms? \(reminder.alarms) are set to ring. Tap to choose which."
                // No sound on purpose: a question for the evening shouldn't startle anyone.
                let when = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.at)
                center.add(UNNotificationRequest(identifier: identifier(for: reminder.day), content: content,
                                                 trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
            }
        }
    }
}
