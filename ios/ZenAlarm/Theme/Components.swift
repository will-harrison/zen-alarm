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
                    Button("Report back", systemImage: "exclamationmark.bubble") { ReportCenter.shared.open() }
                    trailing()
                }
            }
            .overlay(alignment: .bottom) { HoldNotices() }
    }
}
