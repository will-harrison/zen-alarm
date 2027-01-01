import AlarmKit
import AppIntents
import Foundation

/// Runs when the system Stop control is used on any ZenAlarm alert.
/// Handles wake-up sets ("stop one = I'm awake") and refreshes the schedule,
/// which keeps date-based alarms topped up every time an alarm rings.
struct AlarmStopIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Stop Alarm"
    static var openAppWhenRun = false
    static var isDiscoverable = false

    @Parameter(title: "OS alarm ID") var osID: String
    @Parameter(title: "Alarm ID") var specID: String

    init() {}
    init(osID: String, specID: String) {
        self.osID = osID
        self.specID = specID
    }

    func perform() async throws -> some IntentResult {
        guard let os = UUID(uuidString: osID) else { return .result() }
        try? AlarmManager.shared.stop(id: os)
        await AppModel.shared.alarmStopped(osID: os, specID: UUID(uuidString: specID))
        return .result()
    }
}

/// Runs when Snooze is tapped. AlarmKit does the actual snooze countdown;
/// this records when it will ring again so the app can show it and undo it.
struct AlarmSnoozeIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Snooze Alarm"
    static var openAppWhenRun = false
    static var isDiscoverable = false

    @Parameter(title: "OS alarm ID") var osID: String
    @Parameter(title: "Alarm ID") var specID: String
    @Parameter(title: "Label") var label: String
    @Parameter(title: "Minutes") var minutes: Int

    init() {}
    init(osID: String, specID: String, label: String, minutes: Int) {
        self.osID = osID
        self.specID = specID
        self.label = label
        self.minutes = minutes
    }

    func perform() async throws -> some IntentResult {
        guard let os = UUID(uuidString: osID) else { return .result() }
        // With smart wake, nothing rings after the set's last alarm, so a snooze that would ends here.
        guard await AppModel.shared.snoozeFits(specID: UUID(uuidString: specID)) else {
            try? AlarmManager.shared.stop(id: os)
            return .result()
        }
        let counting = await AlarmScheduler.ask(os, for: .countdown) { try AlarmManager.shared.countdown(id: $0) }
        await AppModel.shared.alarmSnoozed(osID: os, specID: UUID(uuidString: specID), label: label, minutes: minutes, counting: counting)
        return .result()
    }
}

/// "Start sleep" for Shortcuts, Siri and the Action button. It opens the app, because
/// iOS only lets the microphone start while the app is on screen.
struct StartSleepIntent: AppIntent {
    static let title: LocalizedStringResource = "Start sleep"
    static let description = IntentDescription("Starts sleep tracking, with smart wake for your next alarm that has it on.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        await SleepTracker.shared.startFromOutside()
        return .result()
    }
}

struct ZenShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartSleepIntent(), phrases: ["Start sleep in \(.applicationName)"],
                    shortTitle: "Start sleep", systemImageName: "bed.double")
    }
}
