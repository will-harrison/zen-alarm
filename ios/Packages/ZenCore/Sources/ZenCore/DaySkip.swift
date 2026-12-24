import Foundation

/// Skipping a whole day's alarms at once. It fills in the same `skipDays` as skipping one alarm.
public enum DaySkip {
    /// Until this hour, "tomorrow" means the morning ahead.
    public static let nightEnds = 4

    /// The day to offer: tomorrow, or in the middle of the night today, while something still rings.
    public static func day(for alarms: [AlarmSpec], now: Date, calendar: Calendar) -> DayKey {
        let today = DayKey(now, calendar: calendar)
        let night = calendar.component(.hour, from: now) < nightEnds
        if night && !Self.alarms(alarms, on: today, now: now, calendar: calendar).isEmpty { return today }
        return today.adding(days: 1, calendar: calendar)
    }

    /// Repeating alarms due on `day` after `now`, skipped or not, earliest first.
    public static func alarms(_ alarms: [AlarmSpec], on day: DayKey, now: Date, calendar: Calendar) -> [AlarmSpec] {
        let weekday = day.weekday(calendar: calendar)
        return alarms.filter { alarm in
            guard alarm.enabled, case .weekly(let days) = alarm.rule, days.contains(weekday),
                  let ring = day.date(at: alarm.time, calendar: calendar) else { return false }
            return ring > max(now, alarm.silencedThrough ?? now)
        }
        .sorted { ($0.time.hour24, $0.time.minute) < ($1.time.hour24, $1.time.minute) }
    }

    /// Of the alarms `shown`, `skipped` miss `day` and the others ring. Alarms that weren't shown stay as they are.
    public static func choose(_ skipped: Set<UUID>, of shown: [UUID], on day: DayKey, in alarms: inout [AlarmSpec]) {
        for i in alarms.indices where shown.contains(alarms[i].id) {
            if skipped.contains(alarms[i].id) { alarms[i].skipDays.insert(day) } else { alarms[i].skipDays.remove(day) }
        }
    }
}

/// US public holidays, and the days beside them that many people get off. Worked out here,
/// so it needs no calendar access and no network.
public enum Holidays {
    private static let publicDates: [[Int]: String] = [
        [1, 1]: "New Year's Day", [6, 19]: "Juneteenth", [7, 4]: "Independence Day", [11, 11]: "Veterans Day", [12, 25]: "Christmas Day",
    ]
    private static let eves: [[Int]: String] = [[12, 24]: "Christmas Eve", [12, 31]: "New Year's Eve"]

    public static func name(of day: DayKey, calendar: Calendar) -> String? {
        // The dates are Gregorian, whichever calendar the phone shows.
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let day = DayKey(day.startOfDay(calendar: calendar), calendar: gregorian)
        let weekday = day.weekday(calendar: gregorian)
        if let name = publicDates[[day.month, day.day]] ?? eves[[day.month, day.day]] { return name }

        switch (day.month, weekday, (day.day - 1) / 7 + 1) {      // the third number: which one of the month
        case (1, 2, 3): return "Martin Luther King Jr. Day"
        case (2, 2, 3): return "Presidents' Day"
        case (5, 2, _) where day.day > 24: return "Memorial Day"
        case (9, 2, 1): return "Labor Day"
        case (10, 2, 2): return "Columbus Day / Indigenous Peoples' Day"
        case (11, 5, 4): return "Thanksgiving"
        case (11, 6, _) where (23...29).contains(day.day): return "Day after Thanksgiving"
        default: break
        }

        // On a Saturday, a public holiday is also taken the Friday before; on a Sunday, the Monday after.
        guard weekday == 6 || weekday == 2 else { return nil }
        let real = day.adding(days: weekday == 6 ? 1 : -1, calendar: gregorian)
        return publicDates[[real.month, real.day]].map { $0 + " (observed)" }
    }

    /// When to ask about the next day's alarms. Late enough to know your plans, early enough not to wake anyone.
    public static let reminderTime = ClockTime(hour12: 8, minute: 0, meridiem: .pm)

    public struct Reminder: Equatable, Sendable {
        public var at: Date
        public var day: DayKey
        public var name: String
        /// How many alarms are set to ring that day.
        public var alarms: Int
    }

    /// The evening before each holiday in the next 60 days, if alarms would ring and none has been skipped yet.
    public static func reminders(alarms: [AlarmSpec], now: Date, calendar: Calendar) -> [Reminder] {
        let today = DayKey(now, calendar: calendar)
        return (0..<60).compactMap { offset -> Reminder? in
            let evening = today.adding(days: offset, calendar: calendar)
            let day = evening.adding(days: 1, calendar: calendar)
            guard let name = name(of: day, calendar: calendar),
                  let at = evening.date(at: reminderTime, calendar: calendar), at > now else { return nil }
            let due = DaySkip.alarms(alarms, on: day, now: at, calendar: calendar)
            guard !due.isEmpty, !due.contains(where: { $0.skipDays.contains(day) }) else { return nil }
            return Reminder(at: at, day: day, name: name, alarms: due.count)
        }
    }
}
