import AlarmKit
import AppIntents
import Foundation

/// Runs when the system Stop control is used on any ZenAlarm alert.
/// Handles wake-up sets ("stop one = I'm up") and refreshes the schedule,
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
        try? AlarmManager.shared.countdown(id: os)
        await AppModel.shared.alarmSnoozed(osID: os, specID: UUID(uuidString: specID), label: label, minutes: minutes)
        return .result()
    }
}
