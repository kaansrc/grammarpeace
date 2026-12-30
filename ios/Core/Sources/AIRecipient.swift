import Foundation

/// Who gets the text. The user agrees to each one before anything is sent, as App Review guideline 5.1.2 asks.
struct AIRecipient: Equatable {
    /// Saved once the user agrees.
    let id: String
    let name: String
    let privacyPolicy: URL?
    private let who: String

    /// `customServer` is the address of an OpenAI-compatible server the user typed in.
    init(provider: Provider, customServer: String? = nil) {
        if let customServer {
            let host = (URL(string: customServer)?.host ?? customServer).lowercased()
            id = "server:\(host)"
            name = host
            privacyPolicy = nil
            who = "your server at \(host)"
            return
        }
        id = provider.rawValue
        switch provider {
        case .claude:
            name = "Anthropic"
            privacyPolicy = URL(string: "https://www.anthropic.com/privacy")
            who = "Anthropic, the company behind Claude"
        case .openai:
            name = "OpenAI"
            privacyPolicy = URL(string: "https://openai.com/privacy")
            who = "OpenAI"
        case .openrouter:
            name = "OpenRouter"
            privacyPolicy = URL(string: "https://openrouter.ai/privacy")
            who = "OpenRouter, which passes it on to the company running the AI model"
        }
    }

    var question: String { "Send your text to \(name)?" }

    var explanation: String {
        """
        Fix, Improve, Tone and Translate send your message, or the part you selected, and your custom dictionary to \(who).

        Nothing else you type is sent.
        """
    }
}
