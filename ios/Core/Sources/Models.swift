import Foundation

enum Provider: String, CaseIterable, Identifiable {
    case claude
    case openai
    case openrouter

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .claude: return "Claude"
        case .openai: return "OpenAI"
        case .openrouter: return "OpenRouter (free)"
        }
    }

    var keyPlaceholder: String {
        switch self {
        case .claude: return "sk-ant-..."
        case .openai: return "sk-..."
        case .openrouter: return "sk-or-..."
        }
    }

    var keyURL: URL {
        switch self {
        case .claude: return URL(string: "https://console.anthropic.com/settings/keys")!
        case .openai: return URL(string: "https://platform.openai.com/api-keys")!
        case .openrouter: return URL(string: "https://openrouter.ai/keys")!
        }
    }
}

enum Tone: String, CaseIterable, Identifiable {
    case professional
    case casual
    case friendly
    case formal
    case concise
    // "Improve" in the UI: better wording, same tone
    case clear

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .professional: return "Professional"
        case .casual: return "Casual"
        case .friendly: return "Friendly"
        case .formal: return "Formal"
        case .concise: return "Concise"
        case .clear: return "Improve"
        }
    }

    /// Tones shown in the keyboard's Tone menu. `clear` has its own Improve button.
    static var menuTones: [Tone] { [.professional, .casual, .friendly, .formal, .concise] }

    /// Same wording as TONES in the Chrome extension's prompts.js.
    var instruction: String {
        switch self {
        case .professional:
            return "Rewrite the text so it sounds professional: clear, polite and suitable for work, without slang."
        case .casual:
            return "Rewrite the text so it sounds casual: everyday words and contractions, like talking to a friend."
        case .friendly:
            return "Rewrite the text so it sounds friendly: warm, welcoming and considerate."
        case .formal:
            return "Rewrite the text so it sounds formal: precise vocabulary, full sentences and no contractions."
        case .concise:
            return "Rewrite the text so it is concise: cut filler and repetition, and keep every important point."
        case .clear:
            return "Improve the text: better flow, clearer sentences and better word choice, at the same level of formality. Prefer simple words over fancy ones and do not add idioms. Keep the author's personality and do not make it generic."
        }
    }
}

enum Language: String, CaseIterable, Identifiable {
    case auto, en, es, fr, de, it, pt, ru, ja, ko, zh, ar, hi, tr, nl, pl

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "Auto-detect"
        case .en: return "English"
        case .es: return "Spanish"
        case .fr: return "French"
        case .de: return "German"
        case .it: return "Italian"
        case .pt: return "Portuguese"
        case .ru: return "Russian"
        case .ja: return "Japanese"
        case .ko: return "Korean"
        case .zh: return "Chinese"
        case .ar: return "Arabic"
        case .hi: return "Hindi"
        case .tr: return "Turkish"
        case .nl: return "Dutch"
        case .pl: return "Polish"
        }
    }

    /// Languages you can translate into (everything except auto).
    static var targets: [Language] { allCases.filter { $0 != .auto } }
}

/// What the user asked the keyboard to do.
enum WritingAction: Equatable {
    case fix
    case tone(Tone)
    case translate(Language)

    var title: String {
        switch self {
        case .fix: return "Fix grammar"
        case .tone(let tone): return tone == .clear ? "Improve" : tone.displayName
        case .translate(let lang): return "Translate to \(lang.displayName)"
        }
    }

    var progressText: String {
        switch self {
        case .fix: return "Checking your text..."
        case .tone(let tone): return tone == .clear ? "Improving your text..." : "Rewriting your text..."
        case .translate: return "Translating your text..."
        }
    }
}
