import SwiftUI
import UIKit

/// For anything that makes an alarm quieter, later or gone (SPEC.md section 17). A tap only explains;
/// a hold acts. Lifting or sliding the finger off before the time is up does nothing.
///
/// VoiceOver, Switch Control and Voice Control can't hold, so for them it asks "are you sure" instead.
/// So does a tap, for anyone who turns on "Confirm with taps" in iOS Settings.
struct HoldButton<Content: View>: View {
    /// What the hold does: "Turn off 6:30 AM".
    let title: String
    let action: () -> Void
    @ViewBuilder let content: Content

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("confirmWithTaps") private var confirmWithTaps = false
    @State private var pressing = false
    @State private var confirming = false

    private func act() {
        // Not `sensoryFeedback`: the button is often gone once it has acted.
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        action()
    }

    var body: some View {
        content
            // Fills up while held. With Reduce Motion it darkens at once instead.
            .overlay(alignment: .leading) {
                Color.black.opacity(0.35)
                    .scaleEffect(x: pressing ? 1 : 0, anchor: .leading)
                    .animation(reduceMotion ? nil : pressing ? .linear(duration: Hold.seconds) : .easeOut(duration: 0.15), value: pressing)
            }
            .clipShape(Capsule())
            .contentShape(Rectangle())
            .onTapGesture { if confirmWithTaps { confirming = true } else { model.explainHold(title) } }
            .onLongPressGesture(minimumDuration: Hold.seconds, maximumDistance: 22, perform: act) { pressing = $0 }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { confirming = true }
            .alert("\(title)?", isPresented: $confirming) {
                Button(title, role: .destructive, action: act)
                Button("Cancel", role: .cancel) {}
            }
    }
}

enum Hold {
    /// Three times iOS's own long press, so neither a slow tap nor an ordinary long press gets there.
    static let seconds = 1.5
}

extension HoldButton {
    /// The usual look. `shows` says that it's a hold: "Hold to save".
    init(_ title: String, shows: String, tint: Color = ZenStyle.stopColor, action: @escaping () -> Void) where Content == HoldLabel<Text> {
        self.init(title: title, action: action) { HoldLabel(tint: tint) { Text(monoNumbers: shows, semibold: true) } }
    }

    init(_ title: String, systemImage: String, tint: Color, action: @escaping () -> Void) where Content == HoldLabel<Image> {
        self.init(title: title, action: action) { HoldLabel(tint: tint) { Image(systemName: systemImage) } }
    }
}

struct HoldLabel<Content: View>: View {
    let tint: Color
    @ViewBuilder let content: Content

    var body: some View {
        content
            .font(.zen(.body, semibold: true))
            .padding(.horizontal, 14).padding(.vertical, 6)
            .frame(minWidth: 44, minHeight: 44)
            .background(tint)
            .foregroundStyle(.white)
    }
}

/// What a change takes away, and the hold that makes it.
struct HoldPanel: View {
    @Environment(AppModel.self) private var model
    let warning: String
    let title: String
    let shows: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            if let hint = model.holdHint { HoldHint(text: hint) }
            Text(monoNumbers: warning, semibold: true)
                .font(.zen(.body, semibold: true)).multilineTextAlignment(.center)
            HoldButton(title, shows: shows, action: action)
        }
        .padding()
        .frame(maxWidth: .infinity)
    }
}

/// Swipe buttons can't be held, so the ones that take a ring away open this.
struct HoldRequest: Identifiable {
    let id = UUID()
    let warning, title, shows: String
    let action: () -> Void
}

struct HoldSheet: View {
    @Environment(\.dismiss) private var dismiss
    let request: HoldRequest

    var body: some View {
        VStack(spacing: 4) {
            HoldPanel(warning: request.warning, title: request.title, shows: request.shows) { request.action(); dismiss() }
            Button("Cancel") { dismiss() }.frame(minHeight: 44)
        }
        .frame(maxHeight: .infinity)
        .background(ZenStyle.background)
        .presentationDetents([.medium])
    }
}

extension View {
    /// Save on the title row. When saving takes a ring away, a hold below the form instead, which says which one.
    func saveOrHold(_ warning: String?, title: String = "Save", shows: String = "Hold to save",
                    disabled: Bool = false, action: @escaping () -> Void) -> some View {
        toolbar {
            if warning == nil {
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: action).disabled(disabled) }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let warning { HoldPanel(warning: warning, title: title, shows: shows, action: action).background(.bar) }
        }
    }
}

/// Shown for a few seconds after a tap on something that takes a hold.
struct HoldHint: View {
    @Environment(\.openURL) private var openURL
    let text: String

    var body: some View {
        HStack {
            Text(monoNumbers: text, style: .subheadline).font(.zen(.subheadline))
            Spacer()
            Button("Can't hold?") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                .font(.zen(.subheadline, semibold: true)).foregroundStyle(ZenStyle.tint)
        }
    }
}

/// Above the tab bar: what the last hold took away, with Undo. It covers the list instead of moving it,
/// so nothing slides under a finger. It stays until it's used, closed or
/// something else changes.
struct HoldNotices: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 8) {
            if let hint = model.holdHint { HoldHint(text: hint).noticeCard() }
            if let undo = model.undo {
                HStack {
                    Text(monoNumbers: undo.text, style: .subheadline).font(.zen(.subheadline))
                    Spacer()
                    Button("Undo") { Task { await model.takeBack() } }
                        .font(.zen(.body, semibold: true)).foregroundStyle(ZenStyle.tint)
                        .frame(minWidth: 44, minHeight: 44)
                    Button("Close", systemImage: "xmark") { model.undo = nil }
                        .labelStyle(.iconOnly).foregroundStyle(ZenStyle.icon)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .noticeCard()
            }
        }
        .buttonStyle(.plain)
        .padding(12)
    }
}

private extension View {
    func noticeCard() -> some View {
        padding(.horizontal, 14).padding(.vertical, 6)
            .frame(maxWidth: 560)
            .background(ZenStyle.highlight, in: RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.2), radius: 6, y: 2)
    }
}
