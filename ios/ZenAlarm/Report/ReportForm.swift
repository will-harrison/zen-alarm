import SwiftUI
import ZenCore

struct ReportForm: View {
    @State private var center = ReportCenter.shared
    @State private var sending = false
    @State private var sent = false
    @State private var problem: String?
    @State private var blocked: Blocked<Problem>?

    /// What keeps Send from sending, from the top of the form down.
    private enum Problem { case notSent, kind, note }

    var body: some View {
        NavigationStack {
            Group {
                if sent {
                    thanks
                } else if let taken = center.taken {
                    ScreenshotChoice(picture: taken)
                } else {
                    form
                }
            }
            .background(ZenStyle.background)
            .navigationTitle(center.taken == nil ? "Report back" : "Use this screenshot?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if center.taken == nil && !sent {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { center.close() }.disabled(sending)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        if sending {
                            ProgressView().accessibilityLabel("Sending")
                        } else {
                            Button("Send") { Task { await send() } }
                        }
                    }
                }
            }
        }
        .interactiveDismissDisabled(sending)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            center.saveDraft()
        }
    }

    private var form: some View {
        Form {
            if let problem {
                Section {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .font(.zen(.subheadline, semibold: true))
                        .id(Problem.notSent)
                }
                .listRowBackground(ZenStyle.highlight)
            }

            Section(header: ZenHeader("What kind?")) {
                VStack {
                    Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                        GridRow { choice(.bug); choice(.crash) }
                        GridRow { choice(.confusing); choice(.idea) }
                    }
                    if blocked != nil && center.draft.type == nil {
                        ProblemLabel("Choose what kind", systemImage: "hand.tap", blocks: blocked?.tap(at: .kind))
                    }
                }
                .id(Problem.kind)
            }

            Section {
                VStack(alignment: .leading) {
                    TextField(center.draft.type?.prompt ?? "What would you like to tell us?", text: $center.draft.note, axis: .vertical)
                        .lineLimit(5...12)
                        .accessibilityIdentifier("Report note")
                    if blocked != nil && center.draft.isNoteEmpty {
                        ProblemLabel("Write a few words", systemImage: "pencil", blocks: blocked?.tap(at: .note))
                    }
                }
                .id(Problem.note)
            } header: {
                ZenHeader("In your words")
            } footer: {
                if center.draft.charactersOver > 0 {
                    Text(monoNumbers: "\(center.draft.charactersOver) characters too long", style: .footnote)
                        .font(.zen(.footnote)).foregroundStyle(ZenStyle.stopColor)
                }
            }

            Section {
                if let data = center.draft.screenshot, let picture = UIImage(data: data) {
                    Image(uiImage: picture)
                        .resizable().scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 320)
                        .accessibilityLabel("The screenshot that will be sent")
                    Button("Redo screenshot", systemImage: "camera.viewfinder") { center.startScreenshot() }
                    Button("Remove screenshot", systemImage: "trash", role: .destructive) { center.draft.screenshot = nil }
                } else {
                    Button("Take a screenshot", systemImage: "camera.viewfinder") { center.startScreenshot() }
                }
            } header: {
                ZenHeader("Screenshot")
            } footer: {
                // Apple asks for this before anything is sent, so it's on screen as the form opens. It sits
                // below the button, which would otherwise end up behind the keyboard.
                Text("Send shares your report with three companies. Hostinger runs our server, GitHub keeps the report in a private list, and Claude, an AI assistant made by Anthropic, helps read it.")
                    .font(.zen(.footnote))
            }

            Section(header: ZenHeader("What gets sent")) {
                let context = ReportCenter.context
                Text(monoNumbers: """
                    Your choice, your words and the screenshot if you add one, plus:
                    App \(context.app)
                    iOS \(context.ios)
                    \(context.device)
                    """, style: .subheadline)
                    .font(.zen(.subheadline))
                Text("Your name and email aren't sent unless you type them. A screenshot can show alarm names or sleep data, so check it first.")
                    .font(.zen(.subheadline)).foregroundStyle(ZenStyle.icon)
                PrivacyLink()
            }

            if !center.draft.isEmpty {
                Section {
                    Button("Delete this draft", role: .destructive) {
                        center.draft = ReportDraft()
                        problem = nil
                        blocked = nil
                    }
                }
            }
        }
        .scrolls(to: blocked)
        .scrollContentBackground(.hidden)
        .disabled(sending)
    }

    private var thanks: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.zen(size: 56, relativeTo: .largeTitle)).foregroundStyle(ZenStyle.success)
                .accessibilityHidden(true)
            Text("Sent. Thank you!").font(.zen(.title2, semibold: true))
            Button { center.close() } label: { Text("Done").foregroundStyle(.white) }.buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func choice(_ type: ReportType) -> some View {
        ChoiceButton(title: type.rawValue.capitalized, selected: center.draft.type == type) { center.draft.type = type }
    }

    private func send() async {
        blocked = center.draft.type == nil ? Blocked(.kind) : center.draft.canSend ? nil : Blocked(.note)
        guard blocked == nil else { return }
        sending = true
        problem = nil
        center.saveDraft()
        defer { sending = false }
        do {
            guard let report = try ReportCenter.context.body(for: center.draft) else { return }
            try await ReportSender().send(report)
            center.draft = ReportDraft()
            center.saveDraft()
            sent = true
        } catch ReportSender.Failure.tooMany {
            problem = "That's a lot of reports in a short time. This one is saved here, so please send it later."
        } catch ReportSender.Failure.notSupported {
            problem = "This device can't send reports. Yours is saved here."
        } catch {
            problem = "It didn't send. Your report is saved here, so you can try again."
        }
        if let problem {
            blocked = Blocked(.notSent)
            AccessibilityNotification.Announcement(problem).post()
        }
    }
}

/// The picture just taken, to use or take again.
private struct ScreenshotChoice: View {
    let picture: Data
    @State private var center = ReportCenter.shared

    var body: some View {
        VStack(spacing: 16) {
            if let image = UIImage(data: picture) {
                Image(uiImage: image)
                    .resizable().scaledToFit()
                    .border(ZenStyle.icon)
                    .accessibilityLabel("The screenshot you just took")
            }
            HStack(spacing: 12) {
                ChoiceButton(title: "Redo", selected: false) { center.startScreenshot() }
                ChoiceButton(title: "Use", selected: true) {
                    center.draft.screenshot = picture
                    center.taken = nil
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Floats over the app while the tester finds the screen they mean.
struct ScreenshotPanel: View {
    var body: some View {
        VStack(spacing: 12) {
            Text("Go to the screen you want to show, then take the picture.")
                .font(.zen(.subheadline)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                ChoiceButton(title: "Cancel", selected: false) { ReportCenter.shared.cancelScreenshot() }
                ChoiceButton(title: "Take picture", selected: true) { ReportCenter.shared.takeScreenshot() }
            }
        }
        .padding(16)
        .frame(maxWidth: 360)
        .background(ZenStyle.background, in: RoundedRectangle(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).stroke(ZenStyle.icon) }
    }
}
