import AlarmKit
import Foundation
import Observation
import SwiftUI
import ZenCore

struct SnoozeInfo: Codable, Hashable {
    var osID: UUID
    var specID: UUID?
    var label: String
    var until: Date?
}

struct WorldPlace: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var timeZoneID: String
    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
}

/// Everything the app persists. One JSON file in Application Support, read by `StateFile`.
struct PersistedState: Codable {
    var alarms: [AlarmSpec] = []
    var timerRecents: [TimerRecent] = []
    var activeTimers: [ActiveTimer] = []
    /// Only filled while reading a file from before Zen moved into timers; see `StateFile.load`.
    var countdowns: [ZenCountdown] = []
    var places: [WorldPlace] = []
    var sleepSessions: [SleepSession] = []
    var snoozes: [SnoozeInfo] = []
    /// OS alarm IDs this app created for alarms and timers that ring at a date (not iOS countdowns).
    var managedIDs: Set<UUID> = []
    var wakeSetNames: [UUID: String] = [:]
    /// Something in the saved file couldn't be read; the app says so until it's dismissed.
    var unreadable = false
    /// OS alarms the app can't read any more. They keep ringing until the user turns them off.
    var heldIDs: Set<UUID> = []
    /// Whether to ask about alarms before a holiday. Nil until it's set: then it goes by the region.
    var holidayReminder: Bool?
    /// This load dropped something. Not saved: it describes one load, not the data.
    var lostEntries = false

    enum CodingKeys: String, CodingKey {
        case alarms, timerRecents, activeTimers, countdowns, places, sleepSessions, snoozes, managedIDs
        case wakeSetNames, unreadable, heldIDs, holidayReminder
    }
}

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    var state: PersistedState
    var authorized = AlarmManager.shared.authorizationState == .authorized
    var lastError: String?
    /// Live AlarmKit states, refreshed from `alarmUpdates`.
    var osStates: [UUID: Alarm.State] = [:]

    let calendarProvider: () -> Calendar = { Calendar.autoupdatingCurrent }
    var calendar: Calendar { calendarProvider() }

    private let file: StateFile = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return StateFile(url: dir.appendingPathComponent("zenalarm-state.json"))
    }()

    private init() {
        state = PersistedState()
        load()
        ZenActionRouter.shared.handler = { [weak self] action in await self?.apply(action) }
        observeAlarmKit()
        NotificationCenter.default.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main) { _ in
            Task { @MainActor in await AppModel.shared.sync() }
        }
    }

    // MARK: Persistence

    /// False until the saved file has been read. Until then nothing is saved or
    /// rescheduled, because the empty list here would replace the real one.
    private var loaded = false

    private func load() {
        guard !loaded, let saved = try? file.load() else { return }
        state = saved
        loaded = true
        if state.lostEntries {
            // iOS still has the alarms the app can't read. Never cancel those silently.
            state.heldIDs.formUnion(((try? AlarmManager.shared.alarms) ?? []).map(\.id))
        }
    }

    func save() {
        guard loaded else { return }
        do {
            try file.save(state)
        } catch {
            lastError = "Couldn't save: \(error.localizedDescription)"
        }
    }

    /// Applies list housekeeping, persists, and brings the OS schedule in line.
    func sync() async {
        load()
        guard loaded else {
            lastError = "Your saved alarms can't be opened right now. Nothing was erased, but changes won't be kept. Try again in a moment."
            return
        }
        let now = Date()
        for action in ZenActionRouter.shared.takePending() { await apply(action, syncAfter: false) }
        state.alarms = AlarmList.ageOut(state.alarms, now: now, calendar: calendar)
        state.wakeSetNames = WakeSet.names(for: state.alarms, keeping: setNames)
        state.timerRecents = TimerRecents.prune(state.timerRecents, now: now)
        state.activeTimers.removeAll { $0.endDate(at: now) < now.addingTimeInterval(-3600) && osState($0) == nil }
        state.snoozes.removeAll { s in
            if let until = s.until, until < now { return true }
            return osStates[s.osID] != nil && osStates[s.osID] != .countdown
        }
        save()
        await AlarmScheduler.shared.sync(model: self, now: now)
        ChimeNotifications.sync(model: self, now: now)
        BedtimeReminder.sync(model: self, now: now)
        HolidayReminder.sync(model: self, now: now)
        BackgroundRefresh.schedule()
    }

    // MARK: AlarmKit observation

    private func observeAlarmKit() {
        Task { @MainActor in
            for await alarms in AlarmManager.shared.alarmUpdates {
                self.osStates = Dictionary(alarms.map { ($0.id, $0.state) }, uniquingKeysWith: { a, _ in a })
                // Snoozed alarms show as countdowns; make sure each one has a banner.
                for alarm in alarms where alarm.state == .countdown && self.state.managedIDs.contains(alarm.id) {
                    if !self.state.snoozes.contains(where: { $0.osID == alarm.id }) {
                        self.state.snoozes.append(SnoozeInfo(osID: alarm.id, specID: nil, label: "Alarm", until: nil))
                    }
                }
                self.state.snoozes.removeAll { self.osStates[$0.osID] != .countdown && ($0.until ?? .distantFuture) < Date() }
                self.state.activeTimers.removeAll { self.osState($0) == nil && $0.endDate(at: Date()) < Date() }
                self.save()
            }
        }
        Task { @MainActor in
            for await auth in AlarmManager.shared.authorizationUpdates {
                self.authorized = auth == .authorized
            }
        }
    }

    func requestAuthorization() async {
        do {
            authorized = try await AlarmManager.shared.requestAuthorization() == .authorized
        } catch {
            lastError = "Alarm permission request failed: \(error.localizedDescription)"
        }
    }

    // MARK: Alarms

    /// `setName` names the alarm's wake-up set; a name already in use joins that set.
    func upsert(_ alarm: AlarmSpec, setName: String) async {
        var a = alarm
        if let id = a.wakeSetID {
            let set = WakeSet.assign(name: setName, to: id, names: setNames)
            a.wakeSetID = set.id
            state.wakeSetNames = set.names
        }
        a.lastUsed = Date()
        if let i = state.alarms.firstIndex(where: { $0.id == a.id }) {
            state.alarms[i] = a
        } else {
            state.alarms.append(a)
        }
        WakeSet.shareSmartWake(from: a, alarms: &state.alarms)
        if !authorized { await requestAuthorization() }
        await sync()
    }

    func setEnabled(_ id: UUID, _ enabled: Bool) async {
        guard let i = state.alarms.firstIndex(where: { $0.id == id }) else { return }
        state.alarms[i].enabled = enabled
        state.alarms[i].lastUsed = Date()
        if enabled { state.alarms[i].silencedThrough = nil }
        // Re-enabling a one-time alarm whose date passed moves it to the next occurrence of that time.
        if enabled, case .once = state.alarms[i].rule,
           Planner.nextRing(of: state.alarms[i], after: Date(), calendar: calendar) == nil {
            state.alarms[i].rule = .once(nextDay(for: state.alarms[i].time))
        }
        await sync()
    }

    func delete(_ id: UUID) async {
        state.alarms.removeAll { $0.id == id }
        await sync()
    }

    func togglePin(_ id: UUID) {
        guard let i = state.alarms.firstIndex(where: { $0.id == id }) else { return }
        state.alarms[i].pinned.toggle()
        save()
    }

    func skipNext(_ id: UUID) async {
        guard let i = state.alarms.firstIndex(where: { $0.id == id }),
              let day = Planner.nextRingDay(of: state.alarms[i], now: Date(), calendar: calendar) else { return }
        state.alarms[i].skipDays.insert(day)
        await sync()
    }

    func setSkips(_ id: UUID, _ days: Set<DayKey>) async {
        guard let i = state.alarms.firstIndex(where: { $0.id == id }) else { return }
        state.alarms[i].skipDays = days
        await sync()
    }

    /// The day the skip screen is open for.
    var skipping: DayKey?

    func skip(_ skipped: Set<UUID>, of shown: [UUID], on day: DayKey) async {
        DaySkip.choose(skipped, of: shown, on: day, in: &state.alarms)
        await sync()
    }

    /// From the holiday reminder. Tapped too late, there is nothing left to skip that day.
    func openSkip(for day: DayKey) {
        tab = .alarms
        if !DaySkip.alarms(state.alarms, on: day, now: Date(), calendar: calendar).isEmpty { skipping = day }
    }

    /// The app only knows US holidays, so elsewhere it doesn't ask unless it's turned on.
    var asksBeforeHolidays: Bool { state.holidayReminder ?? (Locale.current.region == .unitedStates) }

    func askBeforeHolidays(_ on: Bool) async {
        state.holidayReminder = on
        await sync()
    }

    func imUp(wakeSetID: UUID) async {
        WakeSet.imUp(setID: wakeSetID, alarms: &state.alarms, now: Date())
        await sync()
    }

    /// Today if the time is still ahead, otherwise tomorrow.
    func nextDay(for time: ClockTime, now: Date = Date()) -> DayKey {
        let today = DayKey(now, calendar: calendar)
        if let d = today.date(at: time, calendar: calendar), d > now { return today }
        return today.adding(days: 1, calendar: calendar)
    }

    var setNames: [UUID: String] { state.wakeSetNames }

    // MARK: Sleep

    /// The screen that's showing. Alarms is always the landing screen.
    var tab = Tab.alarms

    /// What smart wake can wake for, the next to ring first.
    var smartWakePlans: [SmartWakePlan] { SmartWake.plans(alarms: state.alarms, now: Date(), calendar: calendar) }

    /// "Work" for a set, or the alarm's own label.
    func name(of plan: SmartWakePlan) -> String {
        plan.wakeSetID.flatMap { setNames[$0] } ?? state.alarms.first { $0.id == plan.alarmID }?.displayLabel ?? "Alarm"
    }

    func deleteNights(at offsets: IndexSet) {
        state.sleepSessions.remove(atOffsets: offsets)
        save()
    }

    // MARK: Unreadable data

    /// Dismisses the notice; alarms iOS still has from the old file are turned off with it.
    func dismissUnreadable() {
        for id in state.heldIDs { try? AlarmManager.shared.cancel(id: id) }
        state.heldIDs = []
        state.unreadable = false
        save()
    }

    // MARK: Snooze

    func cancelSnooze(osID: UUID) async {
        try? AlarmManager.shared.stop(id: osID)
        state.snoozes.removeAll { $0.osID == osID }
        await sync()
    }

    // MARK: Actions from intents

    func apply(_ action: ZenAction, syncAfter: Bool = true) async {
        load()
        switch action {
        case .cancelSnooze(let id):
            if let uuid = UUID(uuidString: id) { state.snoozes.removeAll { $0.osID == uuid } }
        case .imUp(let id):
            if let uuid = UUID(uuidString: id) { WakeSet.imUp(setID: uuid, alarms: &state.alarms, now: Date()) }
        }
        if syncAfter { await sync() }
    }

    /// Called by the stop intent when an alarm's Stop is used.
    func alarmStopped(osID: UUID, specID: UUID?) async {
        load()
        let now = Date()
        state.snoozes.removeAll { $0.osID == osID }
        if let specID, let i = state.alarms.firstIndex(where: { $0.id == specID }) {
            state.alarms[i].lastUsed = now
            let stopped = state.alarms[i]
            if let set = stopped.wakeSetID {
                let silenceUntil = now.addingTimeInterval(WakeSet.silenceWindow)
                for j in state.alarms.indices where state.alarms[j].wakeSetID == set && j != i {
                    state.alarms[j].silencedThrough = silenceUntil
                }
            }
        }
        state.activeTimers.removeAll { AlarmScheduler.osID($0) == osID }
        await sync()
    }

    func snoozeFits(specID: UUID?) -> Bool {
        load()
        guard let alarm = state.alarms.first(where: { $0.id == specID }) else { return true }
        return SmartWake.snoozeFits(alarm, at: Date(), alarms: state.alarms, calendar: calendar)
    }

    func alarmSnoozed(osID: UUID, specID: UUID?, label: String, minutes: Int) async {
        load()
        state.snoozes.removeAll { $0.osID == osID }
        state.snoozes.append(SnoozeInfo(osID: osID, specID: specID, label: label,
                                        until: Date().addingTimeInterval(Double(minutes) * 60)))
        save()
    }

    // MARK: Timers

    func osState(_ timer: ActiveTimer) -> Alarm.State? { osStates[AlarmScheduler.osID(timer)] }

    func startTimer(duration: TimeInterval, label: String, buildUp: TimerBuildUp? = nil, recordRecent: Bool = true) async {
        let asked = Date()
        if !authorized { await requestAuthorization() }
        do {
            let timer: ActiveTimer
            if ActiveTimer.needsDate(duration: duration) {
                timer = ActiveTimer(id: UUID(), duration: duration, label: label, startedAt: asked, buildUp: buildUp, ringsAtDate: true)
            } else {
                let id = try await AlarmScheduler.shared.startTimer(duration: duration, label: label)
                timer = ActiveTimer(id: id, duration: duration, label: label, startedAt: Date(), buildUp: buildUp)
            }
            state.activeTimers.append(timer)
            // Only later chimes are scheduled, so a build-up that starts now strikes its first one here.
            if let first = timer.chimes(at: Date()).first, first <= Date() { ZenPlayer.shared.strike() }
            if recordRecent {
                state.timerRecents = TimerRecents.record(state.timerRecents, duration: duration, label: label, buildUp: buildUp, now: Date())
            }
            await sync()
        } catch {
            lastError = "Couldn't start timer: \(error.localizedDescription)"
        }
    }

    // For a timer that rings at a date, `sync` removes and replaces the iOS alarm on pause and
    // resume. For every timer it moves the chimes.

    func cancelTimer(_ id: UUID) async {
        guard let timer = state.activeTimers.first(where: { $0.id == id }) else { return }
        // `sync` leaves an alarm that is ringing or snoozed alone, so stop it here.
        try? AlarmManager.shared.cancel(id: AlarmScheduler.osID(timer))
        state.activeTimers.removeAll { $0.id == id }
        await sync()
    }

    func pauseTimer(_ id: UUID) async {
        try? AlarmManager.shared.pause(id: id)
        if let i = state.activeTimers.firstIndex(where: { $0.id == id }) { state.activeTimers[i].pause(at: Date()) }
        await sync()
    }

    func resumeTimer(_ id: UUID) async {
        try? AlarmManager.shared.resume(id: id)
        if let i = state.activeTimers.firstIndex(where: { $0.id == id }) { state.activeTimers[i].resume(at: Date()) }
        await sync()
    }

    func togglePin(recent key: String) {
        guard let i = state.timerRecents.firstIndex(where: { $0.key == key }) else { return }
        state.timerRecents[i].pinned.toggle()
        save()
    }

    // MARK: World clock

    func addPlace(_ p: WorldPlace) {
        state.places.append(p)
        save()
    }

    func deletePlaces(at offsets: IndexSet) {
        state.places.remove(atOffsets: offsets)
        save()
    }
}
