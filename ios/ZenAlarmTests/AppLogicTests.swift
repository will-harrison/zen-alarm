import AlarmKit
import UserNotifications
import XCTest
@testable import ZenAlarm
import ZenCore

@MainActor
final class AppLogicTests: XCTestCase {
    func testStableIDsAreDeterministicAndDistinct() {
        let a = AlarmScheduler.stableID("alarm|1")
        XCTAssertEqual(a, AlarmScheduler.stableID("alarm|1"))
        XCTAssertNotEqual(a, AlarmScheduler.stableID("alarm|2"))
    }

    func testEditingAnAlarmChangesItsFingerprint() {
        var alarm = AlarmSpec(time: ClockTime(hour12: 7, minute: 0, meridiem: .am), rule: .weekly(RepeatRule.weekdays))
        let before = alarm.scheduleFingerprint
        alarm.time = ClockTime(hour12: 7, minute: 0, meridiem: .pm)
        XCTAssertNotEqual(before, alarm.scheduleFingerprint)
    }

    func testARefusedAlarmIsNamed() {
        let one = AlarmScheduler.refusal(of: ["the 6:30 AM alarm on Fri, Jan 8"], CocoaError(.fileNoSuchFile))
        XCTAssertTrue(one.hasPrefix("iOS didn't accept the 6:30 AM alarm on Fri, Jan 8, so it won't ring."), one)
        let three = AlarmScheduler.refusal(of: ["the 6:30 AM alarm", "b", "c"], CocoaError(.fileNoSuchFile))
        XCTAssertTrue(three.contains("the 6:30 AM alarm and 2 more"), three)
    }

    func testWeekdayMapping() {
        XCTAssertEqual(AlarmScheduler.weekday(1), .sunday)
        XCTAssertEqual(AlarmScheduler.weekday(2), .monday)
        XCTAssertEqual(AlarmScheduler.weekday(7), .saturday)
    }

    /// iOS drops notifications past 64, and which ones is up to iOS.
    func testEveryKindOfNotificationFitsAtOnce() {
        XCTAssertLessThanOrEqual(ChimeNotifications.maxPending + BedtimeReminder.maxPending + HolidayReminder.maxPending + 1, 64)     // and a snoozed bedtime reminder
    }

    func testAHolidayNotificationKnowsItsDay() {
        let day = DayKey(year: 2026, month: 12, day: 5)
        XCTAssertEqual(HolidayReminder.day(from: HolidayReminder.identifier(for: day)), day)
        for other in ["bedtime|820000000", "zen-chime|820000000", "holiday|", "holiday|2026-12"] {
            XCTAssertNil(HolidayReminder.day(from: other), other)
        }
    }

    /// The reminder opens the skip screen only while something still rings that day.
    func testAHolidayReminderTappedTooLateOpensOnlyAlarms() {
        let model = AppModel.shared, before = model.state.alarms
        defer { model.state.alarms = before; model.skipping = nil; model.tab = .alarms }
        let today = DayKey(Date(), calendar: model.calendar), tomorrow = today.adding(days: 1, calendar: model.calendar)
        model.state.alarms = [AlarmSpec(time: ClockTime(hour24: 6, minute: 30), rule: .weekly(RepeatRule.everyDay))]
        model.tab = .sleep
        model.openSkip(for: today.adding(days: -1, calendar: model.calendar))
        XCTAssertEqual(model.tab, .alarms)
        XCTAssertNil(model.skipping)
        model.openSkip(for: tomorrow)
        XCTAssertEqual(model.skipping, tomorrow)
    }

    /// iOS stops the app if the answer to a tapped notification comes back on any other thread.
    func testATappedNotificationIsAnsweredOnTheMainThread() async throws {
        /// `UNNotificationResponse` can't be made any other way outside iOS itself.
        final class EmptyCoder: NSKeyedArchiver {
            override func decodeObject(forKey key: String) -> Any? { nil }
            override func decodeInt64(forKey key: String) -> Int64 { 0 }
        }
        let response = try XCTUnwrap(UNNotificationResponse(coder: EmptyCoder(requiringSecureCoding: false)))
        let notification = try XCTUnwrap(UNNotification(coder: EmptyCoder(requiringSecureCoding: false)))
        notification.setValue(UNNotificationRequest(identifier: "other", content: UNMutableNotificationContent(), trigger: nil), forKey: "request")
        response.setValue(notification, forKey: "notification")
        response.setValue(UNNotificationDefaultActionIdentifier, forKey: "actionIdentifier")
        let delegate: any UNUserNotificationCenterDelegate = ForegroundNotificationDelegate()
        let answered = expectation(description: "answered")
        delegate.userNotificationCenter?(.current(), didReceive: response) {
            XCTAssertTrue(Thread.isMainThread)
            answered.fulfill()
        }
        await fulfillment(of: [answered], timeout: 5)
    }

    /// The app shows the policy in docs/, whole and with no Markdown left in it, and sends nobody to this repo.
    func testThePolicyInTheAppIsTheOneInDocs() throws {
        let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let policy = try String(contentsOf: repo.appending(path: "docs/PRIVACY.md"), encoding: .utf8)
        XCTAssertFalse(policy.contains("github.com"))

        let parts = PrivacyPolicy.parts
        XCTAssertEqual(parts.first, .init(kind: .title, text: "ZenAlarm privacy policy"))
        XCTAssertEqual(parts.filter { $0.kind == .heading }.count, policy.components(separatedBy: "\n## ").count - 1)
        XCTAssertEqual(parts.filter { $0.kind == .bullet }.count, policy.components(separatedBy: "\n- ").count - 1)
        let shown = try parts.map { String(try AttributedString(markdown: $0.text).characters) }.joined(separator: " ")
        for mark in ["**", "](", "##", "`"] { XCTAssertFalse(shown.contains(mark), mark) }
        // Every word is there, in order: only marks, links' addresses and line breaks are gone.
        func words(_ text: String) -> [String] { text.split { !$0.isLetter && !$0.isNumber }.map(String.init) }
        let plain = policy.replacing(/\]\([^)]*\)/, with: "]")
        XCTAssertEqual(words(shown), words(plain))
    }

    /// Without it in both, App Store Connect can refuse the build.
    func testTheAppAndItsExtensionCarryThePrivacyManifest() throws {
        let plugIns = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        let live = try XCTUnwrap(Bundle(url: plugIns.appending(path: "ZenAlarmLiveActivity.appex")))
        for bundle in [Bundle.main, live] {
            let file = try XCTUnwrap(bundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"), bundle.bundlePath)
            let manifest = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil) as? [String: Any]
            XCTAssertEqual(manifest?["NSPrivacyTracking"] as? Bool, false)
            let apis = manifest?["NSPrivacyAccessedAPITypes"] as? [[String: Any]]
            XCTAssertEqual(apis?.compactMap { $0["NSPrivacyAccessedAPIType"] as? String }, ["NSPrivacyAccessedAPICategoryUserDefaults"])
        }
    }

    /// Only the chosen night goes, and it goes from the saved file too.
    func testDeletingANightRemovesOnlyThatOneFromTheSavedFile() throws {
        let model = AppModel.shared
        let before = model.state.sleepSessions
        defer { model.state.sleepSessions = before; model.save() }
        let nights = (0..<3).map { SleepSession(start: Date(timeIntervalSinceReferenceDate: Double($0) * 86_400), smartWakeTarget: nil, smartWakeWindow: 0) }
        model.state.sleepSessions = nights
        model.save()
        let file = StateFile(url: .applicationSupportDirectory.appending(path: "zenalarm-state.json"))
        XCTAssertEqual(try file.load().sleepSessions.map(\.id), nights.map(\.id))

        model.deleteNight(nights[1].id)
        XCTAssertEqual(try file.load().sleepSessions.map(\.id), [nights[0].id, nights[2].id])
    }

    /// The whole Sleep screen with nights on it, kept as pictures. The night being tracked isn't listed.
    func testTheSleepScreenWithNights() async throws {
        let model = AppModel.shared, before = model.state.sleepSessions, tab = model.tab
        defer { model.state.sleepSessions = before; model.tab = tab }
        model.state.sleepSessions = (0..<9).map {
            SleepScreenTests.night(daysAgo: $0, start: Double($0 % 3) - 1, hours: 6.5 + Double($0 % 2), snores: $0 == 0)
        }
        model.tab = .sleep
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first)
        func shoot(_ name: String) {
            let picture = XCTAttachment(image: UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            })
            picture.name = name
            picture.lifetime = .keepAlways
            add(picture)
        }
        try await Task.sleep(for: .seconds(5))
        shoot("Sleep screen")
        func scrolls(_ view: UIView) -> [UIScrollView] { ((view as? UIScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrolls) }
        let list = try XCTUnwrap(scrolls(window).first { $0.contentSize.height > $0.bounds.height && $0.window != nil })
        list.setContentOffset(CGPoint(x: 0, y: 420), animated: false)
        try await Task.sleep(for: .seconds(1))
        shoot("Sleep screen scrolled")
    }

    /// AlarmKit refuses an alarm that has a countdown screen but no countdown.
    func testOnlyAlarmsWithSnoozeHaveACountdownScreen() {
        var alarm = AlarmSpec(time: ClockTime(hour24: 7, minute: 0), rule: .weekly(RepeatRule.weekdays))
        XCTAssertNil(AlarmScheduler.alarmPresentation(alarm).countdown)
        XCTAssertNil(AlarmScheduler.alarmPresentation(alarm).paused)
        alarm.snoozeMinutes = 10
        XCTAssertNotNil(AlarmScheduler.alarmPresentation(alarm).countdown)
    }

    // MARK: Undo

    /// Whatever a tap took away comes back exactly, and nothing else moves.
    func testUndoPutsBackExactlyWhatChanged() async {
        let model = AppModel.shared, before = model.state
        defer { model.state = before; model.undo = nil; model.save() }
        let set = UUID()
        let time = ClockTime(Date() + 3600, calendar: model.calendar)
        let a = AlarmSpec(time: time, rule: .weekly(RepeatRule.everyDay), wakeSetID: set)
        let other = AlarmSpec(time: time, rule: .weekly(RepeatRule.weekdays))
        model.state.alarms = [a, other]
        model.state.wakeSetNames = [set: "Work"]

        let changes: [(String, () async -> Void)] = [
            ("off", { await model.setEnabled(a.id, false) }),
            ("delete", { await model.delete(a.id) }),
            ("skip next", { await model.skipNext(a.id) }),
            ("I'm awake", { await model.imUp(wakeSetID: set) }),
            ("edit", { var later = a; later.time = ClockTime(Date() + 7200, calendar: model.calendar); await model.upsert(later, setName: "Work") }),
        ]
        for (name, change) in changes {
            await change()
            XCTAssertNotEqual(Set(model.state.alarms), [a, other], name)
            XCTAssertNotNil(model.undo, name)
            await model.takeBack()
            XCTAssertEqual(Set(model.state.alarms), [a, other], name)
            XCTAssertEqual(model.state.wakeSetNames[set], "Work", name)
            XCTAssertNil(model.undo, name)
        }
    }

    /// An old Undo must not bring back an old version of an alarm that was changed since.
    func testAnyLaterChangeEndsUndo() async {
        let model = AppModel.shared, before = model.state
        defer { model.state = before; model.undo = nil; model.save() }
        let a = AlarmSpec(time: ClockTime(hour24: 6, minute: 30), rule: .weekly(RepeatRule.everyDay))
        model.state.alarms = [a]
        await model.setEnabled(a.id, false)
        XCTAssertNotNil(model.undo)
        await model.setEnabled(a.id, true)
        XCTAssertNil(model.undo)
        await model.takeBack()
        XCTAssertEqual(model.state.alarms.map(\.enabled), [true])
    }

    /// iOS really has the snooze again: same end, and the app doesn't sweep it away.
    func testUndoBringsACancelledSnoozeBack() async throws {
        let model = AppModel.shared, before = model.state
        defer { model.state = before; model.undo = nil; model.save() }
        try XCTSkipUnless(AlarmManager.shared.authorizationState == .authorized, "alarms aren't allowed in this simulator")
        let until = Date().addingTimeInterval(600), osID = UUID()
        model.state.snoozes = [SnoozeInfo(osID: osID, specID: nil, label: "Gym", until: until)]
        await model.cancelSnooze(osID: osID)
        XCTAssertTrue(model.state.snoozes.isEmpty)
        await model.takeBack()
        XCTAssertNil(model.lastError)
        let again = try XCTUnwrap(model.state.snoozes.first)
        defer { try? AlarmManager.shared.cancel(id: again.osID) }
        XCTAssertEqual(again.until, until)
        XCTAssertEqual(try AlarmManager.shared.alarms.first { $0.id == again.osID }?.state, .countdown)
        await model.sync()
        XCTAssertEqual(model.state.snoozes.map(\.osID), [again.osID])
    }
}

extension ClockTime {
    /// What a clock shows at `date`.
    init(_ date: Date, calendar: Calendar) {
        self.init(hour24: calendar.component(.hour, from: date), minute: calendar.component(.minute, from: date))
    }
}
