import SwiftUI

/// Fix, rewrite or translate text without leaving the app.
struct WriteView: View {
    @ObservedObject var model: SettingsModel
    let openSettings: () -> Void

    @State private var text = ""
    @State private var result: Result?
    @State private var message: String?
    @State private var runningTitle: String?
    @State private var task: Task<Void, Never>?
    @State private var didCopy = false
    @FocusState private var isEditing: Bool

    struct Result {
        let action: WritingAction
        let original: String
        let output: String
        let segments: [TextDiff.Segment]
    }

    private var canRun: Bool {
        runningTitle == nil && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    editor
                    actions
                    if let runningTitle {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(runningTitle).foregroundColor(.secondary)
                            Spacer()
                            Button("Cancel") { cancel() }
                        }
                    }
                    if let message {
                        Text(message).foregroundColor(.secondary)
                    }
                    if let result { resultCard(result) }
                    if !model.hasAPIKey {
                        Button("Add an API key to start") { openSettings() }
                            .buttonStyle(PrimaryButtonStyle())
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .doneButton(while: $isEditing)
            .navigationTitle("GrammarPeace ✌️")
        }
    }

    private var editor: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $text)
                .focused($isEditing)
                .frame(minHeight: 180)
                .scrollContentBackground(.hidden)
            if text.isEmpty {
                Text("Type or paste something")
                    .foregroundColor(.secondary)
                    .padding(.top, 8)
                    .padding(.leading, 5)
                    .allowsHitTesting(false)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(UIColor.secondarySystemBackground)))
    }

    private var actions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button("Fix") { run(.fix) }
                    .buttonStyle(PrimaryButtonStyle())
                Button("Improve") { run(.tone(.clear)) }
                    .buttonStyle(SecondaryButtonStyle())
                Menu("Tone") {
                    ForEach(Tone.menuTones) { tone in
                        Button(tone.displayName) { run(.tone(tone)) }
                    }
                }
                .menuStyle(.button)
                .buttonStyle(SecondaryButtonStyle())
                Menu("Translate") {
                    ForEach(Language.targets) { language in
                        Button(language.displayName) {
                            model.translateTo = language
                            run(.translate(language))
                        }
                    }
                }
                .menuStyle(.button)
                .buttonStyle(SecondaryButtonStyle())
            }
        }
        .disabled(!canRun)
    }

    private func resultCard(_ result: Result) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(result.action.title)
                .font(.footnote.weight(.semibold))
                .foregroundColor(.secondary)
            highlighted(result)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                Button(didCopy ? "Copied" : "Copy") {
                    UIPasteboard.general.string = result.output
                    didCopy = true
                }
                .buttonStyle(PrimaryButtonStyle())
                Button("Use as text") {
                    text = result.output
                    self.result = nil
                }
                .buttonStyle(SecondaryButtonStyle())
                ShareLink(item: result.output) { Image(systemName: "square.and.arrow.up") }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityLabel("Share")
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(UIColor.secondarySystemBackground)))
    }

    private func highlighted(_ result: Result) -> Text {
        // Translations change every word, so a diff is just noise there.
        if case .translate = result.action { return Text(result.output) }
        return result.segments.reduce(Text("")) { (text: Text, segment: TextDiff.Segment) -> Text in
            switch segment.kind {
            case .same: return text + Text(segment.text)
            case .added: return text + Text(segment.text).foregroundColor(.green).bold()
            case .removed: return text + Text(segment.text).foregroundColor(.red).strikethrough()
            }
        }
    }

    private func run(_ action: WritingAction) {
        isEditing = false
        result = nil
        message = nil
        didCopy = false
        guard model.hasAPIKey else { return openSettings() }

        let original = text
        runningTitle = action.progressText
        task = Task {
            do {
                let answer = try await AIClient().run(action, on: original)
                guard !Task.isCancelled else { return }
                let output = TextRules.keepingEdgeWhitespace(of: original, around: answer)
                if output == original {
                    message = action == .fix ? "Looks good. No mistakes found." : "No changes needed."
                } else {
                    result = Result(action: action, original: original, output: output,
                                    segments: TextDiff.segments(old: original, new: output))
                }
            } catch {
                guard !Task.isCancelled else { return }
                if error as? AIError == .permissionNeeded {
                    model.askPermission { run(action) }
                } else {
                    message = error.localizedDescription
                }
            }
            runningTitle = nil
        }
    }

    private func cancel() {
        task?.cancel()
        runningTitle = nil
    }
}
