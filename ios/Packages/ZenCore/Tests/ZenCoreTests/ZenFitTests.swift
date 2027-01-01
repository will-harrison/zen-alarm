import Foundation
import Testing
@testable import ZenCore

/// A build-up is never longer than the time left until the end.
struct ZenFitTests {
    @Test(arguments: [
        (ZenLead(10, .minutes), 360, ZenLead(6, .minutes)),         // a 6 minute timer
        (ZenLead(10, .minutes), 600, ZenLead(10, .minutes)),
        (ZenLead(10, .minutes), 599, ZenLead(9, .minutes)),
        (ZenLead(3, .hours), 2.5 * 3600, ZenLead(2, .hours)),
        (ZenLead(1, .hours), 360, ZenLead(6, .minutes)),            // no hour fits, so minutes
        (ZenLead(2, .weeks), 5 * 3600, ZenLead(5, .hours)),
        (ZenLead(5, .days), 3 * 86400, ZenLead(3, .days)),
        (ZenLead(2, .weeks), 7 * 86400, ZenLead(1, .weeks)),
        (ZenLead(1, .minutes), 60, ZenLead(1, .minutes)),
    ] as [(ZenLead, TimeInterval, ZenLead)])
    func isLoweredToFit(chosen: ZenLead, left: TimeInterval, shown: ZenLead) {
        #expect(chosen.fitted(to: left) == shown)
    }

    @Test func holdsForEveryUnitAndLength() {
        for unit in ZenLead.Unit.allCases {
            for amount in [1, 2, 10, 120] {
                for left: TimeInterval in [0, 1, 59, 60, 61, 3599, 3600, 86399, 86400, 604799, 604800, 5_000_000] {
                    let fitted = ZenLead(amount, unit).fitted(to: left)
                    #expect((fitted == nil) == (left < 60))
                    if let fitted { #expect(fitted.seconds <= left && fitted.amount > 0) }
                }
                #expect(ZenLead(amount, unit).fitted(to: nil) == ZenLead(amount, unit))     // no end chosen yet
            }
        }
    }

    /// An hour from now, measured a moment later, is still an hour.
    @Test func aHairUnderStillFits() {
        #expect(ZenLead(1, .minutes).fitted(to: 59.9999) == ZenLead(1, .minutes))
        #expect(ZenLead(6, .minutes).fitted(to: 359.9999999) == ZenLead(6, .minutes))
        #expect(ZenLead.Unit.hours.most(in: 3599.9999) == 1)
        #expect(ZenLead(1, .minutes).fitted(to: 59.9) == nil)
    }

    @Test func readsAsOneOrMany() {
        #expect(ZenLead(1, .minutes).text == "1 minute" && ZenLead(6, .hours).text == "6 hours")
    }

    @Test func aOneTimeAlarmFitsTooAndARepeatingOneKeepsItsOwn() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(identifier: "America/Chicago"))
        let now = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 18, minute: 54)))
        let once = AlarmSpec(time: ClockTime(hour24: 19, minute: 0), rule: .once(DayKey(now, calendar: cal)))     // 6 minutes away
        #expect(ZenBuildUp.most(for: once, now: now, calendar: cal) == 6)
        #expect(ZenBuildUp.most(for: once, now: now + 345, calendar: cal) == 1)
        #expect(ZenBuildUp.most(for: once, now: now - 7200, calendar: cal) == 60)
        var daily = once
        daily.rule = .weekly(RepeatRule.everyDay)
        #expect(ZenBuildUp.most(for: daily, now: now, calendar: cal) == 60)
    }
}
