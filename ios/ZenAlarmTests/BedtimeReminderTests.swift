import Foundation
import Testing
import UserNotifications
@testable import ZenAlarm
import ZenCore

/// The bedtime reminder's Snooze button brings it back, but never once its alarm has rung.
@MainActor
@Suite(.serialized)
struct BedtimeReminderTests {
    private let model = AppModel.shared
    /// A whole second, as an alarm's time is. A fraction can lose its last digits on the way through a
    /// notification, and then the alarm seems to ring a hair later than it does.
    private let now = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))

    private func request(snooze: Int?, ringsIn minutes: Double) -> UNNotificationRequest {
        BedtimeReminder.request(SmartWake.Reminder(at: now, ring: now + minutes * 60, snooze: snooze), calendar: model.calendar)
    }
    private func time(_ request: UNNotificationRequest?) -> Date? { (request?.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }

    @Test func offersSnoozeOnlyWhenItWouldComeBackInTime() {
        #expect(request(snooze: 10, ringsIn: 480).content.categoryIdentifier == BedtimeReminder.snoozeCategory)
        #expect(request(snooze: nil, ringsIn: 480).content.categoryIdentifier == BedtimeReminder.category)
        #expect(request(snooze: 10, ringsIn: 10).content.categoryIdentifier == BedtimeReminder.category)
    }

    @Test func comesBackAfterItsSnoozeAndNeverAfterItsAlarm() throws {
        let info = request(snooze: 24, ringsIn: 60).content.userInfo
        let again = try #require(BedtimeReminder.again(info, now: now, calendar: model.calendar))
        #expect(abs(try #require(time(again)).timeIntervalSince(now + 24 * 60)) <= 1)
        #expect(again.content.categoryIdentifier == BedtimeReminder.snoozeCategory)
        // 30 minutes before the alarm it can still come back, but for the last time.
        let last = try #require(BedtimeReminder.again(info, now: now + 30 * 60, calendar: model.calendar))
        #expect(last.content.categoryIdentifier == BedtimeReminder.category)
        #expect(BedtimeReminder.again(info, now: now + 36 * 60, calendar: model.calendar) == nil)   // with the alarm
        #expect(BedtimeReminder.again(info, now: now + 90 * 60, calendar: model.calendar) == nil)   // tapped the morning after
        #expect(BedtimeReminder.again([:], now: now, calendar: model.calendar) == nil)
    }

    /// iOS keeps a snoozed reminder through every refresh, until its alarm is turned off.
    @Test func staysThroughARefreshAndGoesWithItsAlarm() async throws {
        let center = UNUserNotificationCenter.current()
        try #require(await center.notificationSettings().authorizationStatus == .authorized, "notifications aren't allowed in this simulator")
        let before = model.state
        defer { model.state = before; model.save(); center.removePendingNotificationRequests(withIdentifiers: [BedtimeReminder.snoozedID]) }
        // Bedtime was 5 minutes ago, for an alarm 2 hours from now.
        func clock(_ date: Date) -> ClockTime {
            ClockTime(hour24: model.calendar.component(.hour, from: date), minute: model.calendar.component(.minute, from: date))
        }
        var alarm = AlarmSpec(time: clock(now + 7200), rule: .weekly(RepeatRule.everyDay))
        alarm.smartWake = 30
        alarm.bedtime = clock(now - 300)
        alarm.bedtimeSnooze = 10
        model.state.alarms = [alarm]
        func snoozed(after refreshes: Int) async throws -> Bool {
            for _ in 0..<refreshes {
                BedtimeReminder.sync(model: model, now: Date())
                try await Task.sleep(for: .seconds(1))
            }
            return await center.pendingNotificationRequests().contains { $0.identifier == BedtimeReminder.snoozedID }
        }
        try await center.add(try #require(BedtimeReminder.again(request(snooze: 10, ringsIn: 120).content.userInfo, now: now, calendar: model.calendar)))
        #expect(try await snoozed(after: 2))
        model.state.alarms[0].enabled = false
        #expect(try await !snoozed(after: 1))
    }
}
