import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    @State private var newWord = ""

    var body: some View {
        NavigationStack {
            Form {
                providerSection
                typingSection
                writingSection
                dictionarySection
                Section {
                    Link("Privacy policy", destination: AppLinks.privacyPolicy)
                    Link("Report a problem", destination: AppLinks.issues)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Settings")
        }
    }

    // MARK: Provider

    private var providerSection: some View {
        Section {
            Picker("Provider", selection: $model.provider) {
                ForEach(Provider.allCases) { provider in
                    Text(provider.displayName).tag(provider)
                }
            }

            SecureField(model.provider.keyPlaceholder, text: $model.apiKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            if model.provider == .claude {
                LabeledField(title: "Model", text: $model.claudeModel, placeholder: SharedSettings.defaultClaudeModel)
            }

            if model.provider == .openai {
                LabeledField(title: "Base URL", text: $model.openaiBaseURL, placeholder: SharedSettings.defaultOpenAIBaseURL)
                LabeledField(title: "Model", text: $model.openaiModel, placeholder: SharedSettings.defaultOpenAIModel)
            }

            HStack {
                Button("Test") { Task { await model.testKey() } }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(model.isTesting)
                if model.isTesting {
                    ProgressView().padding(.leading, 4)
                }
            }

            if let status = model.status {
                Text(status.text)
                    .font(.footnote)
                    .foregroundColor(status.isError ? .red : .green)
            }

            Toggle("Allow sending text to \(model.aiRecipient.name)", isOn: Binding(
                get: { model.isAIAllowed },
                set: { $0 ? model.askPermission() : model.withdrawPermission() }
            ))
        } header: {
            Text("AI provider")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Saved as you type, in your iPhone's Keychain.")
                Link("Get your \(model.provider.displayName) API key", destination: model.provider.keyURL)
            }
        }
    }

    // MARK: Typing

    private var typingSection: some View {
        Section {
            Picker("Layout", selection: $model.letterLayout) {
                Text("Automatic").tag(LetterLayout?.none)
                ForEach(LetterLayout.allCases) { layout in
                    Text(layout.displayName).tag(LetterLayout?.some(layout))
                }
            }
            NavigationLink {
                TypingLanguagesView(selection: $model.typingLanguages)
            } label: {
                HStack {
                    Text("Typing languages")
                    Spacer()
                    Text(model.typingLanguagesSummary).foregroundColor(.secondary)
                }
            }
            Toggle("Suggest words", isOn: $model.suggestsWords)
            Toggle("Fix typos while typing", isOn: $model.autoCorrects)
            Toggle("Number row", isOn: $model.showsNumberRow)
            Toggle("Key click sound", isOn: $model.keyClickSound)
            Toggle("Key vibration", isOn: $model.keyVibration)
        } header: {
            Text("Typing")
        } footer: {
            Text("Changes show up the next time the keyboard opens. They need Full Access.")
        }
    }

    // MARK: Writing

    private var writingSection: some View {
        Section {
            Picker("Grammar language", selection: $model.grammarLanguage) {
                ForEach(Language.allCases) { language in
                    Text(language.displayName).tag(language)
                }
            }
            Picker("Translate to", selection: $model.translateTo) {
                ForEach(Language.targets) { language in
                    Text(language.displayName).tag(language)
                }
            }
            Toggle("Replace without preview", isOn: $model.replaceInstantly)
        } header: {
            Text("Writing tools")
        } footer: {
            Text("Without the preview, Fix changes your message right away. Undo is one tap.")
        }
    }

    // MARK: Dictionary

    private var dictionarySection: some View {
        Section {
            HStack {
                TextField("Add a word", text: $newWord)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit { addWord() }
                Button("Add") { addWord() }
                    .disabled(newWord.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            ForEach(model.dictionary, id: \.self) { word in
                Text(word)
            }
            .onDelete { model.removeWords(at: $0) }
        } header: {
            Text("Custom dictionary")
        } footer: {
            Text("Names and words that should never be changed. They're sent along with your text so the AI knows them.")
        }
    }

    private func addWord() {
        model.addWord(newWord)
        newWord = ""
    }
}

private struct TypingLanguagesView: View {
    @Binding var selection: [String]

    var body: some View {
        List {
            Section {
                ForEach(Language.targets) { language in
                    Button {
                        toggle(language.rawValue)
                    } label: {
                        HStack {
                            Text(language.displayName).foregroundColor(.primary)
                            Spacer()
                            if selection.contains(language.rawValue) {
                                Image(systemName: "checkmark").foregroundColor(.primary)
                            }
                        }
                    }
                }
            } footer: {
                Text("Pick up to three. With none picked, the keyboard uses your iPhone's languages. A word that's right in any of them is never changed.")
            }
        }
        .navigationTitle("Typing languages")
    }

    private func toggle(_ code: String) {
        if let index = selection.firstIndex(of: code) {
            selection.remove(at: index)
        } else if selection.count < 3 {
            selection.append(code)
        }
    }
}

private struct LabeledField: View {
    let title: String
    @Binding var text: String
    let placeholder: String

    var body: some View {
        HStack {
            Text(title)
            TextField(placeholder, text: $text)
                .multilineTextAlignment(.trailing)
                .foregroundColor(.secondary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
        }
    }
}
