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
    /// Screen title on the far left with any `+` button on the same row, far right.
    /// Every screen has Report back beside it.
    func zenScreenTitle(_ title: String) -> some View {
        navigationTitle(title).toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                Button("Report back", systemImage: "exclamationmark.bubble") { ReportCenter.shared.open() }
            }
    }
}
