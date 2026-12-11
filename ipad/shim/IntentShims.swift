// iPad preview build only: stand-ins for the AlarmKit stop / snooze intents.
import Foundation

struct AlarmStopIntent: ShimIntent {
    var osID: String
    var specID: String

    func run() async {
        guard let os = UUID(uuidString: osID) else { return }
        await AppModel.shared.alarmStopped(osID: os, specID: UUID(uuidString: specID))
    }
}

struct AlarmSnoozeIntent: ShimIntent {
    var osID: String
    var specID: String
    var label: String
    var minutes: Int

    func run() async {
        guard let os = UUID(uuidString: osID) else { return }
        await AppModel.shared.alarmSnoozed(osID: os, specID: UUID(uuidString: specID), label: label, minutes: minutes)
    }
}
