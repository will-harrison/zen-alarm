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

extension View {
    /// Screen title on the far left with any `+` button on the same row, far right.
    func zenScreenTitle(_ title: String) -> some View {
        navigationTitle(title).toolbarTitleDisplayMode(.inlineLarge)
    }
}
