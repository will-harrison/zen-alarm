import SwiftUI

/// The box a list shows when it's empty. Tapping anywhere in it starts a new entry.
struct EmptyStateButton: View {
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .foregroundStyle(ZenStyle.icon)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Opens the policy, which has to stay true of what the app saves, hears and sends.
struct PrivacyLink: View {
    static let page = URL(string: "https://github.com/will-harrison/zen-alarm/blob/main/docs/PRIVACY.md")!

    var body: some View { Link("Privacy policy", destination: Self.page).font(.zen(.subheadline)) }
}

/// Above the tab bar: what the last change took away, with Undo. It covers the list instead of
/// moving it, so nothing slides under a finger. It stays until it's used, closed or something else changes.
struct UndoNotice: View {
    @Environment(AppModel.self) private var model

    var body: some View {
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
            .buttonStyle(.plain)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .frame(maxWidth: 560)
            .background(ZenStyle.highlight, in: RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.2), radius: 6, y: 2)
            .padding(12)
        }
    }
}

/// One choice in a row of equal-width choices; the selected one is filled.
struct ChoiceButton: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.zen(.body, semibold: true))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? ZenStyle.accent : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                .foregroundStyle(selected ? .white : .primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension View {
    /// Screen title on the far left. On the same row, far right: Report back, then
    /// the screen's own `+` button if it has one.
    func zenScreenTitle<Trailing: View>(_ title: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) -> some View {
        navigationTitle(title).toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    // The report service takes reports from ZenAlarm only, not from ZenTest (D45).
                    if Bundle.main.bundleIdentifier == "com.willharrison.zenalarm" {
                        Button("Report back", systemImage: "exclamationmark.bubble") { ReportCenter.shared.open() }
                    }
                    trailing()
                }
            }
            .overlay(alignment: .bottom) { UndoNotice() }
    }
}
