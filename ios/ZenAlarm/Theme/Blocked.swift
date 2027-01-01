import SwiftUI

/// Save, Start or Send was tapped while `problem` was in the way. Every tap is a new one, so a second tap scrolls again.
struct Blocked<Problem: Hashable>: Equatable {
    let problem: Problem
    private let tap = UUID()
    init(_ problem: Problem) { self.problem = problem }

    /// This tap, if it's `problem` that was in its way.
    func tap(at problem: Problem) -> UUID? { problem == self.problem ? tap : nil }
}

/// What's missing, where it can be fixed. VoiceOver moves here when it blocks.
struct ProblemLabel: View {
    let text: String
    let icon: String
    /// The last tap it blocked, if it did.
    let blocks: UUID?
    @AccessibilityFocusState private var focused: Bool

    init(_ text: String, systemImage: String, blocks: UUID?) {
        self.text = text
        icon = systemImage
        self.blocks = blocks
    }

    var body: some View {
        Label(text, systemImage: icon)
            .font(.zen(.footnote, semibold: true))
            .foregroundStyle(ZenStyle.warning)
            .accessibilityFocused($focused)
            .task(id: blocks) {
                // VoiceOver can't move to a row that is still on its way in.
                guard blocks != nil, (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
                focused = true
            }
    }
}

extension View {
    /// SPEC section 18: a form that can't go forward scrolls to what blocks it. Give that row `.id(problem)`.
    func scrolls<Problem: Hashable>(to blocked: Blocked<Problem>?) -> some View { modifier(ScrollToProblem(blocked: blocked)) }
}

private struct ScrollToProblem<Problem: Hashable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let blocked: Blocked<Problem>?

    func body(content: Content) -> some View {
        ScrollViewReader { form in
            content.onChange(of: blocked) { _, new in
                guard let new else { return }
                withAnimation(reduceMotion ? nil : .smooth) { form.scrollTo(new.problem, anchor: .center) }
            }
        }
    }
}
