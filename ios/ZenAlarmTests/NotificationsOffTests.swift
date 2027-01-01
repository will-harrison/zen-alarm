import SwiftUI
import Testing
@testable import ZenAlarm

/// Chimes and reminders are notifications. Turned off in Settings they never come, and nothing else would say so.
@MainActor
struct NotificationsOffTests {
    @Test func theTimerFormSaysSoOnlyWhenItMatters() throws {
        let model = AppModel.shared, before = model.notificationsOff
        defer { model.notificationsOff = before }
        func height(zen: Bool, off: Bool) throws -> CGFloat {
            model.notificationsOff = off
            var options = ZenOptions()
            options.on = zen
            let form = VStack { ZenFields(options: .constant(options), end: { $0 + 600 }) }.frame(width: 361).environment(model)
            return try #require(ImageRenderer(content: form).uiImage).size.height
        }
        #expect(try height(zen: true, off: true) > height(zen: true, off: false))
        #expect(try height(zen: false, off: true) == height(zen: false, off: false))
    }
}
