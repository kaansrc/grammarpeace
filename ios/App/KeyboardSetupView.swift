import SwiftUI

/// Walks through turning on the keyboard and shows what's still missing.
struct KeyboardSetupView: View {
    @ObservedObject var model: SettingsModel
    let openSettings: () -> Void

    @State private var tryText = ""
    @FocusState private var isTrying: Bool
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                form
                    // Keyboards have different heights. Switching to a taller one would leave the field behind it.
                    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidChangeFrameNotification)) { _ in
                        model.refreshKeyboardStatus()
                        guard isTrying else { return }
                        withAnimation { scroll.scrollTo(Self.tryField, anchor: .center) }
                    }
            }
            // The keyboard covers the tab bar, and return adds a line here instead of closing it.
            .scrollDismissesKeyboard(.immediately)
            .doneButton(while: $isTrying)
            .navigationTitle("Keyboard")
        }
    }

    private static let tryField = "try"

    private var form: some View {
        Form {
            Section {
                SetupStep(isDone: model.hasAPIKey, title: "Add an API key", detail: "OpenRouter has free ones.")
                SetupStep(
                    isDone: model.isKeyboardEnabled, title: "Turn on the keyboard",
                    detail: "Tap Open iPhone Settings, then Keyboards, and switch on GrammarPeace. If you land on the main page, go to Apps > GrammarPeace first."
                )
                SetupStep(
                    isDone: model.hasSeenFullAccess, title: "Allow Full Access",
                    detail: "On the same screen. iOS blocks the AI, key sounds and your settings without it. This gets its check mark after you open the keyboard once."
                )
                if !model.hasAPIKey {
                    Button("Add API key") { openSettings() }
                }
                Button("Open iPhone Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            } header: {
                Text(model.isSetUp ? "You're all set" : "Set up the keyboard")
            } footer: {
                Text("Only text you ask to fix, rewrite or translate is sent, together with your custom dictionary, and only to the AI provider you picked. Typing, suggestions and corrections stay on your phone.")
            }

            Section {
                TextField("Tap here, then hold 🌐 to switch to GrammarPeace", text: $tryText, axis: .vertical)
                    .lineLimit(4...8)
                    .focused($isTrying)
                    .id(Self.tryField)
                    // The keyboard has had time to report Full Access by now.
                    .onChange(of: tryText) { _ in model.refreshKeyboardStatus() }
            } header: {
                Text("Try it")
            }

            Section("Good to know") {
                Tip(symbol: "hand.tap", text: "Tap ✌️ Fix to correct the whole message, or select a part first.")
                Tip(symbol: "space", text: "Hold the space bar and slide to move the cursor.")
                Tip(symbol: "delete.left", text: "Hold delete to remove whole words. Tap it right after a correction to get your word back.")
                Tip(symbol: "character", text: "Hold a letter for accents like ç, ğ, é or ñ.")
            }
        }
    }
}

private struct SetupStep: View {
    let isDone: Bool
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 22))
                .foregroundColor(isDone ? .green : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium)
                if !isDone {
                    Text(detail)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isDone ? "Done" : "Not done")
    }
}

private struct Tip: View {
    let symbol: String
    let text: String

    var body: some View {
        Label {
            Text(text).font(.subheadline)
        } icon: {
            Image(systemName: symbol).foregroundColor(.primary)
        }
    }
}
