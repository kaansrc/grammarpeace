import Foundation

struct AIError: LocalizedError, Equatable {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }

    /// Nothing was sent. The app and the keyboard ask for permission when they get this.
    static let permissionNeeded = AIError("Allow sending your text to the AI first.")
    static let extraText = AIError("The AI added its own notes to the text, so nothing was changed. Try again.")
    static let tooLong = AIError("The answer was cut off, so nothing was replaced. Try a shorter piece of text or select part of it.")
}

/// Request bodies and response parsing, kept apart from networking so they can be tested.
enum AIWire {
    /// The rewrite is about as long as the input, so the token limit has to grow with it.
    /// A cut-off answer would replace the user's text with half a message.
    static func outputBudget(for text: String, minimum: Int) -> Int {
        min(16000, max(minimum, text.utf8.count / 2 + 1024))
    }

    /// Fixing mistakes hardly makes a text longer. When it does, the model wrote its thinking into the answer.
    static func isPlausibleFix(_ answer: String, of original: String) -> Bool {
        answer.count <= original.count * 3 / 2 + 40
    }

    static func claudeBody(_ prompt: Prompt, model: String, defaultModel: String, maxTokens: Int) -> [String: Any] {
        var body: [String: Any] = [
            "model": model,
            "max_tokens": maxTokens,
            "system": prompt.system,
            "messages": [["role": "user", "content": prompt.user]],
        ]
        // Rewrites are simple, low effort keeps the keyboard fast.
        // Only set it on the default model since older models reject the parameter.
        if model == defaultModel { body["output_config"] = ["effort": "low"] }
        return body
    }

    static func chatBody(_ prompt: Prompt, model: String, maxTokens: Int, isOpenAI: Bool) -> [String: Any] {
        var body: [String: Any] = [
            "model": model,
            // OpenAI renamed the parameter, compatible servers still use the old name.
            isOpenAI ? "max_completion_tokens" : "max_tokens": maxTokens,
            "messages": [
                ["role": "system", "content": prompt.system],
                ["role": "user", "content": prompt.user],
            ],
        ]
        // These think before answering by default, which is slow and eats the token limit.
        if isOpenAI, ["gpt-5", "gpt-5-mini", "gpt-5-nano"].contains(model) {
            body["reasoning_effort"] = "minimal"
        }
        return body
    }

    static func claudeText(_ json: [String: Any]) throws -> String {
        switch json["stop_reason"] as? String {
        case "refusal": throw AIError("Claude declined to rewrite this text.")
        case "max_tokens": throw AIError.tooLong
        default: break
        }
        // Content can include thinking blocks, so only join the text blocks.
        let blocks = json["content"] as? [[String: Any]] ?? []
        let text = blocks
            .filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
        return try cleaned(text, provider: "Claude")
    }

    static func chatText(_ json: [String: Any], provider: String) throws -> String {
        guard let choice = (json["choices"] as? [[String: Any]])?.first,
              let message = choice["message"] as? [String: Any] else {
            throw AIError("Invalid response from \(provider).")
        }
        if choice["finish_reason"] as? String == "length" { throw AIError.tooLong }
        if let refusal = message["refusal"] as? String, !refusal.isEmpty {
            throw AIError("\(provider) refused to respond: \(refusal)")
        }
        return try cleaned(message["content"] as? String ?? "", provider: provider)
    }

    static func errorMessage(status: Int, json: [String: Any], provider: String) -> String {
        let detail = (json["error"] as? [String: Any])?["message"] as? String ?? json["error"] as? String
        switch status {
        case 401, 403: return "\(provider) didn't accept your API key. Check it in the GrammarPeace app."
        case 402: return "Your \(provider) account is out of credit."
        case 429: return "\(provider) says you've hit your limit. Wait a moment and try again."
        case 500...599: return "\(provider) is having trouble right now. Try again in a moment."
        default: return detail ?? "\(provider) request failed (\(status))."
        }
    }

    /// The prompts ask for the text inside <text> tags. Anything outside them is a note or reasoning, and must
    /// not end up in someone's message. If a model changes its mind and writes a second version, the last one counts.
    /// Smaller models sometimes leave the tags out, then the whole answer does.
    static func cleaned(_ answer: String, provider: String) throws -> String {
        var text = answer
        if let end = text.range(of: "</think>") { text = String(text[end.upperBound...]) }
        if let end = text.range(of: "</text>", options: .backwards) { text = String(text[..<end.lowerBound]) }
        if let start = text.range(of: "<text>", options: .backwards) { text = String(text[start.upperBound...]) }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw AIError("\(provider) returned an empty response. Please try again.") }
        return text
    }
}
