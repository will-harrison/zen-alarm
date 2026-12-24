import SwiftUI
import UIKit
import ZenCore

/// Runs Report back in a window of its own above the app. The screen being reported
/// stays exactly as it was, and a picture can be taken even with a sheet open.
@MainActor @Observable
final class ReportCenter {
    static let shared = ReportCenter()

    var draft: ReportDraft
    /// Just taken, and not yet chosen with "Use".
    var taken: Data?
    @ObservationIgnored private var window: ReportWindow?
    @ObservationIgnored private let file: URL

    init(file: URL = .applicationSupportDirectory.appending(path: "report-draft.json")) {
        self.file = file
        draft = (try? JSONDecoder().decode(ReportDraft.self, from: Data(contentsOf: file))) ?? ReportDraft()
    }

    static let context: ReportContext = {
        let info = Bundle.main.infoDictionary
        let version = ProcessInfo.processInfo.operatingSystemVersion
        var system = utsname()
        uname(&system)
        let device = withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return ReportContext(
            app: "\(info?["CFBundleShortVersionString"] ?? "") (\(info?["CFBundleVersion"] ?? ""))",
            ios: "\(version.majorVersion).\(version.minorVersion)" + (version.patchVersion > 0 ? ".\(version.patchVersion)" : ""),
            device: device)
    }()

    /// Keeps the draft on the phone, locked whenever the phone is. An empty one leaves no file.
    func saveDraft() {
        if draft.isEmpty {
            try? FileManager.default.removeItem(at: file)
        } else {
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? JSONEncoder().encode(draft).write(to: file, options: [.atomic, .completeFileProtection])
        }
    }

    // MARK: The window

    func open() {
        guard window == nil, let app = Self.appWindow, let scene = app.windowScene else { return }
        let window = ReportWindow(windowScene: scene)
        window.host.onDismiss = { [weak self] in self?.close() }
        self.window = window
        window.makeKeyAndVisible()
        window.host.showForm()
    }

    func close() {
        saveDraft()
        taken = nil
        window?.host.hideForm { [self] in
            window?.isHidden = true
            window = nil
            Self.appWindow?.makeKey()
        }
    }

    /// Puts the form away and leaves a small panel, so the tester can go to the screen they mean.
    func startScreenshot() {
        taken = nil
        saveDraft()
        window?.host.showPanel()
    }

    func takeScreenshot() {
        guard let app = Self.appWindow else { return }
        // This window isn't drawn, so the panel is never in the picture.
        taken = Self.picture(of: app)
        window?.host.showForm()
    }

    func cancelScreenshot() { window?.host.showForm() }

    static func picture(of window: UIWindow) -> Data {
        UIGraphicsImageRenderer(bounds: window.bounds).jpegData(withCompressionQuality: 0.6) { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
    }

    static var appWindow: UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first { !($0 is ReportWindow) && $0.windowLevel == .normal && !$0.isHidden }
    }
}

/// Clear, and lets every touch through except on the panel or the form.
private final class ReportWindow: UIWindow {
    let host = ReportHost()

    override init(windowScene: UIWindowScene) {
        super.init(windowScene: windowScene)
        windowLevel = .normal + 1
        rootViewController = host
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === host.view ? nil : hit
    }
}

private final class ReportHost: UIViewController, UIAdaptivePresentationControllerDelegate {
    var onDismiss = {}
    private var panel: UIViewController?

    func showForm() {
        panel?.view.removeFromSuperview()
        panel?.removeFromParent()
        panel = nil
        let form = UIHostingController(rootView: ReportForm().zenDefaults())
        form.presentationController?.delegate = self
        present(form, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func hideForm(then done: @escaping () -> Void) {
        guard presentedViewController != nil else { return done() }     // already swiped away
        dismiss(animated: !UIAccessibility.isReduceMotionEnabled, completion: done)
    }

    func showPanel() {
        dismiss(animated: !UIAccessibility.isReduceMotionEnabled)
        let panel = UIHostingController(rootView: ScreenshotPanel().zenDefaults())
        panel.sizingOptions = .intrinsicContentSize
        panel.view.backgroundColor = .clear
        panel.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(panel)
        view.addSubview(panel.view)
        NSLayoutConstraint.activate([
            panel.view.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            panel.view.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -32),
            // Above the tab bar, so every tab can still be reached.
            panel.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -72),
        ])
        panel.didMove(toParent: self)
        self.panel = panel
        UIAccessibility.post(notification: .screenChanged, argument: panel.view)
    }

    /// Swiped away. The draft is kept.
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { onDismiss() }
}

private extension View {
    /// What `RootView` sets for the rest of the app; this window has no `RootView`.
    func zenDefaults() -> some View {
        tint(ZenStyle.accent).font(.zen(.body)).foregroundStyle(ZenStyle.text)
    }
}
