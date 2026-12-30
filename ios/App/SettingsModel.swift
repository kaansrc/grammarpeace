import SwiftUI

/// Bridges SharedSettings to SwiftUI. Every change is written straight through,
/// so the keyboard picks it up the next time it opens.
@MainActor
final class SettingsModel: ObservableObject {
    private let store = SharedSettings.shared

    @Published var provider: Provider { didSet { store.provider = provider; loadKey() } }
    /// Saved as you type so switching provider or leaving the app never loses it.
    @Published var apiKey = "" {
        didSet {
            guard apiKey != oldValue else { return }
            status = store.setAPIKey(apiKey, for: provider) ? nil : Status(
                text: "Couldn't save to the Keychain. Check that the App Group is set up for both targets.", isError: true
            )
        }
    }
    @Published var claudeModel: String { didSet { store.claudeModel = claudeModel } }
    @Published var openaiBaseURL: String { didSet { store.openaiBaseURL = openaiBaseURL } }
    @Published var openaiModel: String { didSet { store.openaiModel = openaiModel } }
    @Published var grammarLanguage: Language { didSet { store.grammarLanguage = grammarLanguage } }
    @Published var translateTo: Language { didSet { store.translateTo = translateTo } }
    @Published var replaceInstantly: Bool { didSet { store.replaceInstantly = replaceInstantly } }
    @Published var keyClickSound: Bool { didSet { store.keyClickSound = keyClickSound } }
    @Published var keyVibration: Bool { didSet { store.keyVibration = keyVibration } }
    @Published var letterLayout: LetterLayout? { didSet { store.letterLayout = letterLayout } }
    @Published var showsNumberRow: Bool { didSet { store.showsNumberRow = showsNumberRow } }
    @Published var autoCorrects: Bool { didSet { store.autoCorrects = autoCorrects } }
    @Published var suggestsWords: Bool { didSet { store.suggestsWords = suggestsWords } }
    @Published var typingLanguages: [String] { didSet { store.typingLanguages = typingLanguages } }
    @Published var dictionary: [String] { didSet { store.customDictionary = dictionary } }

    @Published private(set) var isKeyboardEnabled = false
    @Published private(set) var hasSeenFullAccess = false
    @Published var status: Status? = nil
    @Published var isTesting = false

    @Published var permissionRequest: PermissionRequest?

    /// Shown as a sheet before text goes to a provider for the first time.
    struct PermissionRequest: Identifiable {
        let id = UUID()
        let recipient: AIRecipient
        let onAllow: () -> Void
    }

    struct Status: Equatable {
        let text: String
        let isError: Bool
    }

    init() {
        provider = store.provider
        claudeModel = store.claudeModel
        openaiBaseURL = store.openaiBaseURL
        openaiModel = store.openaiModel
        grammarLanguage = store.grammarLanguage
        translateTo = store.translateTo
        replaceInstantly = store.replaceInstantly
        keyClickSound = store.keyClickSound
        keyVibration = store.keyVibration
        letterLayout = store.letterLayout
        showsNumberRow = store.showsNumberRow
        autoCorrects = store.autoCorrects
        suggestsWords = store.suggestsWords
        typingLanguages = store.typingLanguages
        dictionary = store.customDictionary
        loadKey()
        refreshKeyboardStatus()
    }

    var hasAPIKey: Bool {
        store.usesCustomServer || !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isSetUp: Bool { hasAPIKey && isKeyboardEnabled && hasSeenFullAccess }

    var typingLanguagesSummary: String {
        let names = typingLanguages.compactMap { Language(rawValue: $0)?.displayName }
        return names.isEmpty ? "Automatic" : names.joined(separator: ", ")
    }

    // MARK: Permission

    var aiRecipient: AIRecipient { store.aiRecipient }
    var isAIAllowed: Bool { store.isAIAllowed }

    func askPermission(then onAllow: @escaping () -> Void = {}) {
        permissionRequest = PermissionRequest(recipient: store.aiRecipient, onAllow: onAllow)
    }

    func allow(_ request: PermissionRequest) {
        store.isAIAllowed = true
        permissionRequest = nil
        request.onAllow()
    }

    func withdrawPermission() {
        objectWillChange.send()
        store.isAIAllowed = false
    }

    // MARK: Keyboard

    func refreshKeyboardStatus() {
        // iOS only tells the language of active keyboards. Ours has the one from project.yml, for "multiple languages".
        isKeyboardEnabled = UITextInputMode.activeInputModes.contains { $0.primaryLanguage == "mul" }
        // The keyboard can only write this with Full Access.
        hasSeenFullAccess = isKeyboardEnabled && store.keyboardLastSeen != nil
    }

    private func loadKey() {
        apiKey = store.apiKey(for: provider)
        status = nil
    }

    func testKey() async {
        if let problem = validate(apiKey) {
            status = Status(text: problem, isError: true)
            return
        }
        isTesting = true
        defer { isTesting = false }
        do {
            let output = try await AIClient(settings: store).run(.fix, on: "This are a test.")
            status = Status(text: "Works. Got back: \"\(output)\"", isError: false)
        } catch let error as AIError where error == .permissionNeeded {
            askPermission { Task { await self.testKey() } }
        } catch {
            status = Status(text: error.localizedDescription, isError: true)
        }
    }

    func addWord(_ word: String) {
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !dictionary.contains(trimmed) else { return }
        dictionary.append(trimmed)
    }

    func removeWords(at offsets: IndexSet) {
        dictionary.remove(atOffsets: offsets)
    }

    private func validate(_ key: String) -> String? {
        if store.usesCustomServer { return nil }
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Enter your \(provider.displayName) API key." }
        switch provider {
        case .claude where !trimmed.hasPrefix("sk-ant-"):
            return "Claude keys start with \"sk-ant-\"."
        case .openrouter where !trimmed.hasPrefix("sk-or-"):
            return "OpenRouter keys start with \"sk-or-\"."
        default:
            return nil
        }
    }
}
