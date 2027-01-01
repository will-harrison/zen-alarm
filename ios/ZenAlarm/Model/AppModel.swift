import AlarmKit
import Foundation
import Observation
import SwiftUI
import UserNotifications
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
    /// Snoozes "I'm awake" ended, until they would have rung: turning it off brings them back.
    var endedSnoozes: [SnoozeInfo] = []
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
        case wakeSetNames, unreadable, heldIDs, holidayReminder, endedSnoozes
    }
}

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    var state: PersistedState
    var permission = AlarmManager.shared.authorizationState
    var authorized: Bool { permission == .authorized }
    var lastError: String?
    /// Live AlarmKit states, refreshed from `alarmUpdates`.
    var osStates: [UUID: Alarm.State] = [:]

    let calendarProvider: () -> Calendar = { Calendar.autoupdatingCurrent }
    var calendar: Calendar { calendarProvider() }

    /// Notifications are turned off in Settings, so chimes and reminders never come.
    var notificationsOff = false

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

    /// The last sync asked for. The next waits for it: two at once leave iOS with alarms the app doesn't know about.
    @ObservationIgnored private var syncing: Task<Void, Never>?

    /// Applies list housekeeping, persists, and brings the OS schedule in line.
    func sync() async {
        let last = syncing
        let this = Task {
            await last?.value
            await syncNow()
        }
        syncing = this
        await this.value
    }

    private func syncNow() async {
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
        // `alarmUpdates` can be behind: a snooze that still reads as ringing would lose its banner here.
        if let alarms = try? AlarmManager.shared.alarms { readStates(alarms) }
        state.snoozes.removeAll { s in
            if let until = s.until, until < now { return true }
            return osStates[s.osID] != nil && osStates[s.osID] != .countdown
        }
        state.endedSnoozes.removeAll { ($0.until ?? now) <= now }
        save()
        await AlarmScheduler.shared.sync(model: self, now: now)
        ChimeNotifications.sync(model: self, now: now)
        BedtimeReminder.sync(model: self, now: now)
        HolidayReminder.sync(model: self, now: now)
        readClips()
        BackgroundRefresh.schedule()
        notificationsOff = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    // MARK: AlarmKit observation

    private func observeAlarmKit() {
        Task { @MainActor in
            for await alarms in AlarmManager.shared.alarmUpdates {
                self.readStates(alarms)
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
                self.permission = auth
            }
        }
    }

    private func readStates(_ alarms: [Alarm]) {
        osStates = Dictionary(alarms.map { ($0.id, $0.state) }, uniquingKeysWith: { a, _ in a })
    }

    func requestAuthorization() async {
        do {
            permission = try await AlarmManager.shared.requestAuthorization()
        } catch {
            lastError = "Alarm permission request failed: \(error.localizedDescription)"
        }
    }

    // MARK: Undo

    /// What the last change took away, and how to put it back. Gone once anything else changes.
    struct Undo {
        var text: String
        var restore: @MainActor () async -> Void
    }

    var undo: Undo? {
        didSet { if let undo { AccessibilityNotification.Announcement(undo.text).post() } }
    }

    func takeBack() async {
        let taken = undo
        undo = nil
        await taken?.restore()
    }

    /// Every change to an alarm goes through here. With a `text`, it offers to put back what changed.
    private func change(undo text: String? = nil, _ body: () -> Void) async {
        let before = state.alarms, names = state.wakeSetNames, snoozes = state.snoozes
        body()
        let changed = before.filter { !state.alarms.contains($0) }
        let ended = snoozes.filter { !state.snoozes.contains($0) }
        undo = text.map { text in
            Undo(text: text) { [weak self] in
                await self?.change {
                    guard let self else { return }
                    self.state.alarms.removeAll { alarm in changed.contains { $0.id == alarm.id } }
                    self.state.alarms += changed
                    // A deleted alarm may have been the last of its set, and its name went with it.
                    self.state.wakeSetNames.merge(names) { now, _ in now }
                }
                for snooze in ended {
                    if let until = snooze.until, until > Date() { await self?.snoozeAgain(snooze, until: until) }
                }
            }
        }
        await sync()
    }

    // MARK: Alarms

    private static let notAllowed = "ZenAlarm isn't allowed to set alarms. Turn on Alarms for it in the Settings app."

    /// `setName` names the alarm's wake-up set; a name already in use joins that set.
    func upsert(_ alarm: AlarmSpec, setName: String) async {
        var a = alarm
        if let id = a.wakeSetID {
            let set = WakeSet.assign(name: setName, to: id, names: setNames)
            a.wakeSetID = set.id
            state.wakeSetNames = set.names
        }
        a.lastUsed = Date()
        a.silencedThrough = nil     // it rings when the edit screen said it would
        if !authorized { await requestAuthorization() }
        let old = state.alarms.first { $0.id == a.id }
        let warning = old.flatMap { WakeSafety.warning(from: $0, to: a, now: Date(), calendar: calendar) }
        if !authorized { lastError = "Saved, but it won't ring. " + Self.notAllowed }
        await change(undo: warning.map { "Saved. " + $0 }) {
            if let i = state.alarms.firstIndex(where: { $0.id == a.id }) {
                state.alarms[i] = a
            } else {
                state.alarms.append(a)
            }
            WakeSet.shareSmartWake(from: a, alarms: &state.alarms)
        }
    }

    func setEnabled(_ id: UUID, _ enabled: Bool) async {
        guard let i = state.alarms.firstIndex(where: { $0.id == id }) else { return }
        await change(undo: enabled ? nil : "\(state.alarms[i].time.display) is off.") {
            state.alarms[i].enabled = enabled
            state.alarms[i].lastUsed = Date()
            if enabled { state.alarms[i].silencedThrough = nil }
            // Re-enabling a one-time alarm whose date passed moves it to the next occurrence of that time.
            if enabled, case .once = state.alarms[i].rule,
               Planner.nextRing(of: state.alarms[i], after: Date(), calendar: calendar) == nil {
                state.alarms[i].rule = .once(nextDay(for: state.alarms[i].time))
            }
        }
    }

    /// The alarms a row stands for. In Recent that can be several that are the same.
    private func row(_ alarm: AlarmSpec) -> Set<UUID> {
        alarm.enabled ? [alarm.id] : AlarmList.copies(of: alarm, in: state.alarms)
    }

    func delete(_ id: UUID) async {
        guard let alarm = state.alarms.first(where: { $0.id == id }) else { return }
        let ids = row(alarm)
        await change(undo: "\(alarm.time.display) is deleted.") { state.alarms.removeAll { ids.contains($0.id) } }
    }

    func togglePin(_ id: UUID) {
        guard let alarm = state.alarms.first(where: { $0.id == id }) else { return }
        let ids = row(alarm)
        for i in state.alarms.indices where ids.contains(state.alarms[i].id) {
            state.alarms[i].pinned = !alarm.pinned && state.alarms[i].id == id
        }
        save()
    }

    func skipNext(_ id: UUID) async {
        guard let i = state.alarms.firstIndex(where: { $0.id == id }),
              let day = Planner.nextRingDay(of: state.alarms[i], now: Date(), calendar: calendar) else { return }
        await setSkips(id, state.alarms[i].skipDays.union([day]))
    }

    func setSkips(_ id: UUID, _ days: Set<DayKey>) async {
        guard let i = state.alarms.firstIndex(where: { $0.id == id }) else { return }
        var new = state.alarms[i]
        new.skipDays = days
        await change(undo: WakeSafety.warning(from: state.alarms[i], to: new, now: Date(), calendar: calendar).map { "Saved. " + $0 }) {
            state.alarms[i] = new
        }
    }

    /// The day the skip screen is open for.
    var skipping: DayKey?

    func skip(_ skipped: Set<UUID>, of shown: [UUID], on day: DayKey) async {
        let label = Format.dayLabel(day.startOfDay(calendar: calendar), calendar: calendar)
        let text = "\(skipped.count) alarm\(skipped.count == 1 ? "" : "s") won't ring on \(label)."
        await change(undo: skipped.isEmpty ? nil : text) { DaySkip.choose(skipped, of: shown, on: day, in: &state.alarms) }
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
        let now = Date()
        var silenced = state.alarms
        let last = ([WakeSet.imUp(setID: wakeSetID, alarms: &silenced, now: now, calendar: calendar)]
                    + state.snoozes.filter { isIn(wakeSetID, $0) }.map(\.until)).compactMap { $0 }.max()
        await change(undo: last.map { "\(setNames[wakeSetID] ?? "The set") is silent through \(Format.time($0, calendar: calendar))." }) {
            quiet(wakeSetID, now: now)
        }
    }

    /// "I'm awake": the set's snoozes end, and its other alarms are silenced.
    private func quiet(_ set: UUID, now: Date) {
        let snoozed = state.snoozes.filter { isIn(set, $0) }
        for snooze in snoozed { try? AlarmManager.shared.stop(id: snooze.osID) }
        state.snoozes.removeAll { snoozed.contains($0) }
        state.endedSnoozes += snoozed
        WakeSet.imUp(setID: set, alarms: &state.alarms, now: now, calendar: calendar)
    }

    /// Back to asleep: what "I'm awake" or Stop silenced rings again, and a snooze it ended goes on.
    func ringAgain(wakeSetID: UUID) async {
        let snoozes = state.endedSnoozes.filter { isIn(wakeSetID, $0) }
        await change { WakeSet.ringAgain(setID: wakeSetID, alarms: &state.alarms) }
        for snooze in snoozes { if let until = snooze.until, until > Date() { await snoozeAgain(snooze, until: until) } }
    }

    private func isIn(_ set: UUID, _ snooze: SnoozeInfo) -> Bool {
        state.alarms.contains { $0.id == snooze.specID && $0.wakeSetID == set }
    }

    /// On until the last ring it silenced would have come.
    func isAwake(_ set: UUID, now: Date) -> Bool {
        state.alarms.contains { $0.wakeSetID == set && ($0.silencedThrough ?? now) > now }
            || state.endedSnoozes.contains { ($0.until ?? now) > now && isIn(set, $0) }
    }

    func offersAwake(_ set: UUID, now: Date) -> Bool {
        isAwake(set, now: now) || WakeSet.canBeAwake(setID: set, alarms: state.alarms, snoozed: state.snoozes.contains { isIn(set, $0) },
                                                     now: now, calendar: calendar)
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

    /// The next ring of any alarm.
    var nextRing: Date? { state.alarms.compactMap { Planner.nextRing(of: $0, after: Date(), calendar: calendar) }.min() }

    /// What smart wake can wake for, the next to ring first.
    var smartWakePlans: [SmartWakePlan] { SmartWake.plans(alarms: state.alarms, now: Date(), calendar: calendar) }

    /// "Work" for a set, or the alarm's own label.
    func name(of plan: SmartWakePlan) -> String {
        plan.wakeSetID.flatMap { setNames[$0] } ?? state.alarms.first { $0.id == plan.alarmID }?.displayLabel ?? "Alarm"
    }

    /// Nights that are over, newest first. The one being tracked is saved as it goes, but isn't one yet.
    var nights: [SleepSession] { state.sleepSessions.filter { $0.id != SleepTracker.shared.session?.id } }

    /// Saves a night, or what there is of it so far. The newest 30 are kept.
    func keep(_ night: SleepSession) {
        state.sleepSessions = Array(([night] + state.sleepSessions.filter { $0.id != night.id }).prefix(30))
        save()
    }

    func deleteNight(_ id: UUID) {
        state.sleepSessions.removeAll { $0.id == id }
        save()
        readClips()
    }

    /// The sounds recorded on each night, as they are on disk.
    private(set) var clips: [UUID: [SleepClip]] = [:]

    /// Deletes what shouldn't be kept any longer, and reads what's left.
    func readClips() {
        guard loaded else { return }
        let nights = Set(state.sleepSessions.map(\.id))
        SleepClips.prune(nights: nights, now: Date())
        clips = Dictionary(uniqueKeysWithValues: nights.map { ($0, SleepClips.clips(of: $0)) }).filter { !$0.value.isEmpty }
    }

    func deleteClips(_ unwanted: [SleepClip]) {
        ClipPlayer.shared.stop()
        for clip in unwanted { try? FileManager.default.removeItem(at: clip.url) }
        readClips()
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
        let cancelled = state.snoozes.first { $0.osID == osID }
        try? AlarmManager.shared.stop(id: osID)
        state.snoozes.removeAll { $0.osID == osID }
        undo = nil
        if let cancelled, let until = cancelled.until {
            undo = Undo(text: "\(cancelled.label) won't ring again at \(until.formatted(date: .omitted, time: .shortened)).") { [weak self] in
                await self?.snoozeAgain(cancelled, until: until)
            }
        }
        await sync()
    }

    private func snoozeAgain(_ snooze: SnoozeInfo, until: Date) async {
        guard until > Date() else { lastError = Self.tooLate; return }
        do {
            var again = snooze
            again.osID = try await AlarmScheduler.shared.snoozeAgain(state.alarms.first { $0.id == snooze.specID }, label: snooze.label, until: until)
            state.snoozes.append(again)
            state.endedSnoozes.removeAll { $0.osID == snooze.osID }
            save()
        } catch {
            lastError = "Couldn't bring the snooze back: \(error.localizedDescription)"
        }
    }

    private static let tooLate = "It's too late to undo: it would have rung by now."

    // MARK: Actions from intents

    func apply(_ action: ZenAction, syncAfter: Bool = true) async {
        load()
        switch action {
        case .cancelSnooze(let id):
            if let uuid = UUID(uuidString: id) {
                state.snoozes.removeAll { $0.osID == uuid }
                state.activeTimers.removeAll { AlarmScheduler.osID($0) == uuid }     // a timer's Cancel is the same button
            }
        case .imUp(let id):
            if let uuid = UUID(uuidString: id) { quiet(uuid, now: Date()) }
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
                WakeSet.imUp(setID: set, alarms: &state.alarms, now: now, calendar: calendar, stopped: specID)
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

    /// If iOS isn't `counting` the snooze down, a new iOS alarm does, so it still rings.
    func alarmSnoozed(osID: UUID, specID: UUID?, label: String, minutes: Int, counting: Bool) async {
        load()
        state.snoozes.removeAll { $0.osID == osID }
        let until = Date().addingTimeInterval(Double(minutes) * 60)
        let snooze = SnoozeInfo(osID: osID, specID: specID, label: label, until: until)
        guard counting else { return await snoozeAgain(snooze, until: until) }
        state.snoozes.append(snooze)
        save()
    }

    // MARK: Timers

    func osState(_ timer: ActiveTimer) -> Alarm.State? { osStates[AlarmScheduler.osID(timer)] }

    func startTimer(duration: TimeInterval, label: String, buildUp: TimerBuildUp? = nil, recordRecent: Bool = true) async {
        let asked = Date()
        undo = nil
        if !authorized { await requestAuthorization() }
        guard authorized else { lastError = "The timer didn't start. " + Self.notAllowed; return }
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
        guard await AlarmScheduler.ask(AlarmScheduler.osID(timer), for: nil, { try AlarmManager.shared.cancel(id: $0) }) else {
            lastError = "Couldn't cancel this timer, so it may still ring. Try again."
            return
        }
        state.activeTimers.removeAll { $0.id == id }
        let now = Date(), left = timer.remaining(at: now)
        undo = left <= 0 ? nil : Undo(text: "\(timer.label.isEmpty ? TimerRecents.format(timer.duration) + " timer" : timer.label) is cancelled.") { [weak self] in
            // It rings when it would have. If it was paused, that moves with the clock.
            let still = timer.remaining(at: Date())
            guard still > 0 else { self?.lastError = Self.tooLate; return }
            await self?.startTimer(duration: still, label: timer.label, buildUp: timer.buildUp, recordRecent: false)
        }
        await sync()
    }

    // iOS counts the other timers, so the app's timer changes only once iOS has done it. Otherwise
    // the app could say that a timer is running when it's still paused and won't ring.

    func pauseTimer(_ id: UUID) async {
        guard let timer = state.activeTimers.first(where: { $0.id == id }) else { return }
        if timer.ringsAtDate != true, await !AlarmScheduler.ask(id, for: .paused, { try AlarmManager.shared.pause(id: $0) }) {
            lastError = "Couldn't pause this timer, so it's still running. Try again."
            return
        }
        if let i = state.activeTimers.firstIndex(where: { $0.id == id }) { state.activeTimers[i].pause(at: Date()) }
        await sync()
    }

    func resumeTimer(_ id: UUID) async {
        guard let timer = state.activeTimers.first(where: { $0.id == id }) else { return }
        if timer.ringsAtDate != true, await !AlarmScheduler.ask(id, for: .countdown, { try AlarmManager.shared.resume(id: $0) }) {
            lastError = "Couldn't resume this timer, so it won't ring. Try again, or cancel it and start a new one."
            return
        }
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

    func deletePlace(_ id: UUID) {
        state.places.removeAll { $0.id == id }
        save()
    }
}
