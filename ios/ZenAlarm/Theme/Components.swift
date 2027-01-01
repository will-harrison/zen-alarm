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
    var body: some View { NavigationLink("Privacy policy") { PrivacyPolicy() }.font(.zen(.subheadline)) }
}

/// The policy this version came with: docs/PRIVACY.md, packed into the app, so it needs no network.
struct PrivacyPolicy: View {
    struct Part: Equatable {
        enum Kind { case title, heading, bullet, text }
        var kind: Kind
        var text: String
    }

    /// Only the Markdown the policy uses: two levels of heading, bullets, and paragraphs that run over several lines.
    static func parts(of markdown: String) -> [Part] {
        var parts: [Part] = []
        var open = false      // the last part goes on until an empty line
        for line in markdown.split(separator: "\n", omittingEmptySubsequences: false).map({ $0.trimmingCharacters(in: .whitespaces) }) {
            let marks: [(String, Part.Kind)] = [("# ", .title), ("## ", .heading), ("- ", .bullet)]
            if line.isEmpty {
                open = false
            } else if let (mark, kind) = marks.first(where: { line.hasPrefix($0.0) }) {
                parts.append(Part(kind: kind, text: String(line.dropFirst(mark.count))))
                open = kind == .bullet
            } else if open {
                parts[parts.count - 1].text += " " + line
            } else {
                parts.append(Part(kind: .text, text: line))
                open = true
            }
        }
        return parts
    }

    static let parts = Bundle.main.url(forResource: "PRIVACY", withExtension: "md")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }.map(parts) ?? []

    var body: some View {
        ScrollView { PolicyText().padding().frame(maxWidth: 680, alignment: .leading).frame(maxWidth: .infinity) }
            .background(ZenStyle.background)
            .navigationTitle("Privacy policy").navigationBarTitleDisplayMode(.inline)
    }
}

struct PolicyText: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(PrivacyPolicy.parts.enumerated()), id: \.offset) { _, part in
                switch part.kind {
                case .title: Text(part.text).font(.zen(.title2, semibold: true)).accessibilityAddTraits(.isHeader)
                case .heading: Text(part.text).font(.zen(.headline, semibold: true)).padding(.top, 8).accessibilityAddTraits(.isHeader)
                case .bullet: HStack(alignment: .firstTextBaseline, spacing: 8) { Text("•").accessibilityHidden(true); words(part.text) }
                case .text: words(part.text)
                }
            }
        }
        .font(.zen(.body)).foregroundStyle(ZenStyle.text).tint(ZenStyle.tint)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func words(_ markdown: String) -> Text {
        var text = (try? AttributedString(markdown: markdown)) ?? AttributedString(markdown)
        for run in text.runs where run.inlinePresentationIntent == .stronglyEmphasized {
            text[run.range].font = .zen(.body, semibold: true)
        }
        for run in text.runs where run.link != nil { text[run.range].underlineStyle = .single }
        return Text(monoNumbers: text)
    }
}

/// Below the title of every screen, once alarms were refused or turned off in Settings. Not while iOS is still asking.
struct NotAllowedNotice: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.permission == .denied {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            } label: {
                Label("Alarms are turned off, so nothing will ring. Tap to open Settings.", systemImage: "exclamationmark.triangle.fill")
                    .font(.zen(.subheadline, semibold: true)).foregroundStyle(ZenStyle.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(ZenStyle.highlight, in: RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal, 16)
            }
            .buttonStyle(.plain)
        }
    }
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

/// Below a switch that needs notifications, while they're turned off in Settings.
struct NotificationsOff: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.notificationsOff {
            Button {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
            } label: {
                ProblemLabel("Notifications are off for ZenAlarm, so this can't reach you. Tap to open Settings.", systemImage: "bell.slash", blocks: nil)
            }
        }
    }
}

/// How long a snooze lasts. A menu, because 24 minutes is a long way on a stepper.
struct SnoozePicker: View {
    let title: String
    @Binding var minutes: Int

    var body: some View {
        // Its own label, because a picker's ignores the font for numbers. It fills the row, so a tap anywhere on it works.
        Menu {
            Picker(title, selection: $minutes) {
                ForEach(1...60, id: \.self) { Text("\($0) min").tag($0) }
            }
        } label: {
            LabeledContent {
                HStack(spacing: 4) {
                    Text(monoNumbers: "\(minutes) min")
                    Image(systemName: "chevron.up.chevron.down").font(.zen(.caption, semibold: true)).accessibilityHidden(true)
                }
                .foregroundStyle(ZenStyle.tint)
            } label: {
                Text(title).foregroundStyle(ZenStyle.text)
            }
            .frame(minHeight: 30)
            .contentShape(Rectangle())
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
            .safeAreaInset(edge: .top) { NotAllowedNotice() }
    }
}
