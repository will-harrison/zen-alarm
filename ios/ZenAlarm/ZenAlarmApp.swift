import SwiftUI
import UIKit
import UserNotifications

@main
struct ZenAlarmApp: App {
    @Environment(\.scenePhase) private var scenePhase
    private let model = AppModel.shared
    private let notificationDelegate = ForegroundNotificationDelegate()

    init() {
        UNUserNotificationCenter.current().delegate = notificationDelegate
        BedtimeReminder.registerButtons()
        // Screen titles in Montserrat, like the original Title component.
        if let large = UIFont(name: "Montserrat-Regular", size: 32), let small = UIFont(name: "Montserrat-Regular", size: 17) {
            UINavigationBar.appearance().largeTitleTextAttributes = [.font: large]
            UINavigationBar.appearance().titleTextAttributes = [.font: small]
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(SleepTracker.shared)
                .task {
                    if !model.authorized { await model.requestAuthorization() }
                    await ChimeNotifications.requestPermission()
                    await model.sync()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.sync() } }
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.id)) {
            await AppModel.shared.sync()
        }
    }
}

/// Zen chime notifications play their sound even when the app is open.
final class ForegroundNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.sound, .banner]
    }

    /// The holiday reminder opens the skip screen. The bedtime reminder: its buttons start sleep or snooze it, a tap only opens the Sleep screen.
    /// On the main actor, because iOS stops the app if its answer comes back on another thread.
    @MainActor
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           let day = HolidayReminder.day(from: response.notification.request.identifier) {
            AppModel.shared.openSkip(for: day)
        }
        guard BedtimeReminder.isReminder(response) else { return }
        if response.actionIdentifier == BedtimeReminder.startAction {
            await SleepTracker.shared.startFromOutside()
        } else if response.actionIdentifier == BedtimeReminder.snoozeAction {
            await BedtimeReminder.snooze(response)
        } else if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            AppModel.shared.tab = .sleep
        }
    }
}

enum Tab: Hashable { case alarms, timers, sleep, world }

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            AlarmsView()
                .tabItem { Label("Alarms", systemImage: "alarm") }
                .tag(Tab.alarms)
            TimersView()
                .tabItem { Label("Timers", systemImage: "timer") }
                .tag(Tab.timers)
            SleepView()
                .tabItem { Label("Sleep", systemImage: "bed.double") }
                .tag(Tab.sleep)
            WorldClockView()
                .tabItem { Label("World", systemImage: "globe") }
                .tag(Tab.world)
        }
        .tint(ZenStyle.accent)
        .font(.zen(.body))
        .foregroundStyle(ZenStyle.text)
        .safeAreaInset(edge: .top) {
            if !model.authorized {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                } label: {
                    Label("Alarms are off: allow ZenAlarm to schedule alarms in Settings", systemImage: "exclamationmark.triangle.fill")
                        .font(.zen(.footnote, semibold: true))
                        .frame(maxWidth: .infinity)
                        .padding(10)
                        .background(.red.opacity(0.15))
                }
                .buttonStyle(.plain)
            }
        }
        .alert("Something went wrong", isPresented: Binding(get: { model.lastError != nil },
                                                            set: { if !$0 { model.lastError = nil } })) {
            Button("OK") { model.lastError = nil }
        } message: {
            Text(model.lastError ?? "")
        }
    }
}
