import AlarmKit
import AppIntents
import Foundation

/// Actions that can be triggered from the Live Activity (lock screen / Dynamic Island).
/// LiveActivityIntents run in the app's process. The app registers a handler at
/// launch; if it isn't registered yet, the action is queued and applied on next sync.
enum ZenAction: Codable, Sendable {
    case cancelSnooze(alarmID: String)
    case imUp(wakeSetID: String)
}

@MainActor
final class ZenActionRouter {
    static let shared = ZenActionRouter()
    var handler: ((ZenAction) async -> Void)?
    private let queueKey = "zen.pendingActions"

    func dispatch(_ action: ZenAction) async {
        if let handler {
            await handler(action)
        } else {
            var pending = takePending()
            pending.append(action)
            if let data = try? JSONEncoder().encode(pending) {
                UserDefaults.standard.set(data, forKey: queueKey)
            }
        }
    }

    func takePending() -> [ZenAction] {
        guard let data = UserDefaults.standard.data(forKey: queueKey),
              let list = try? JSONDecoder().decode([ZenAction].self, from: data) else { return [] }
        UserDefaults.standard.removeObject(forKey: queueKey)
        return list
    }
}

struct CancelSnoozeIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Cancel Snooze"
    static var description = IntentDescription("Stops a snoozed alarm so it doesn't ring again.")

    @Parameter(title: "Alarm ID") var alarmID: String

    init() {}
    init(alarmID: String) { self.alarmID = alarmID }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarmID) {
            try? AlarmManager.shared.stop(id: id)
        }
        await ZenActionRouter.shared.dispatch(.cancelSnooze(alarmID: alarmID))
        return .result()
    }
}

struct ImUpIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "I'm Up"
    static var description = IntentDescription("Silences the rest of this wake-up set for 4 hours.")

    @Parameter(title: "Wake-up set ID") var wakeSetID: String

    init() {}
    init(wakeSetID: String) { self.wakeSetID = wakeSetID }

    func perform() async throws -> some IntentResult {
        await ZenActionRouter.shared.dispatch(.imUp(wakeSetID: wakeSetID))
        return .result()
    }
}
