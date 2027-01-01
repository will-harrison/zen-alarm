import Foundation
import Testing
@testable import ZenCore

/// What the World screen says about a place. Same cases as android WorldClockTest.
struct WorldClockTests {
    private func at(_ home: String, _ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int = 0) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: home)!
        return cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }

    private func text(_ zone: String, from home: String, at now: Date) -> String {
        WorldClock.text(TimeZone(identifier: zone)!, home: TimeZone(identifier: home)!, now: now)
    }

    @Test func theDayIsTheOneThere() {
        let la = "America/Los_Angeles", paris = "Europe/Paris", ny = "America/New_York"
        #expect(text(la, from: ny, at: at(ny, 2027, 1, 15, 0, 30)).hasPrefix("Yesterday"))
        #expect(text(la, from: ny, at: at(ny, 2027, 1, 15, 3)).hasPrefix("Today"))
        #expect(text(paris, from: la, at: at(paris, 2027, 1, 15, 0, 30)).hasPrefix("Tomorrow"))
    }

    /// The day goes by the whole date: where months meet, the 31st is before the 1st.
    @Test(arguments: [(2027, 1), (2027, 2), (2027, 3), (2028, 3), (2027, 5)]) func theDayIsRightWhereMonthsMeet(year: Int, month: Int) {
        let la = "America/Los_Angeles", paris = "Europe/Paris", ny = "America/New_York"
        #expect(text(la, from: ny, at: at(ny, year, month, 1, 0, 30)).hasPrefix("Yesterday"))
        #expect(text(paris, from: la, at: at(paris, year, month, 1, 0, 30)).hasPrefix("Tomorrow"))
    }

    @Test(arguments: [
        ("Europe/London", "same time"), ("America/New_York", "-5 h"), ("Asia/Tokyo", "+9 h"), ("Asia/Kolkata", "+5.5 h"),
    ]) func theDifferenceIsInHours(zone: String, words: String) {
        #expect(text(zone, from: "Europe/London", at: at("Europe/London", 2027, 1, 15, 12)) == "Today, " + words)
    }
}
