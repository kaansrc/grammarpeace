import Foundation

/// Calls Claude, OpenAI (or any OpenAI-compatible endpoint), or OpenRouter.
struct AIClient {
    var settings: SharedSettings = .shared

    func run(_ action: WritingAction, on text: String) async throws -> String {
        let prompt: Prompt
        switch action {
        case .fix:
            prompt = Prompts.grammar(text, language: settings.grammarLanguage, dictionary: settings.customDictionary)
        case .tone(let tone):
            prompt = Prompts.tone(text, tone: tone, dictionary: settings.customDictionary)
        case .translate(let language):
            prompt = Prompts.translate(text, to: language, dictionary: settings.customDictionary)
        }
        let maxTokens = AIWire.outputBudget(for: text, minimum: settings.maxTokens)
        let answer = try await complete(prompt, maxTokens: maxTokens)
        guard action == .fix, !AIWire.isPlausibleFix(answer, of: text) else { return answer }
        // It rarely happens twice in a row.
        let second = try await complete(prompt, maxTokens: maxTokens)
        guard AIWire.isPlausibleFix(second, of: text) else { throw AIError.extraText }
        return second
    }

    private func complete(_ prompt: Prompt, maxTokens: Int) async throws -> String {
        let provider = settings.provider
        let key = settings.apiKey(for: provider)
        let isCustomServer = settings.usesCustomServer
        guard !key.isEmpty || isCustomServer else {
            throw AIError("Add your \(provider.displayName) API key in the GrammarPeace app.")
        }
        // Every request goes through here, so nothing leaves the phone before the user agrees.
        guard settings.isAIAllowed else { throw AIError.permissionNeeded }

        switch provider {
        case .claude:
            let body = AIWire.claudeBody(
                prompt, model: settings.claudeModel, defaultModel: SharedSettings.defaultClaudeModel, maxTokens: maxTokens
            )
            let json = try await send(
                body, to: "https://api.anthropic.com/v1/messages",
                headers: ["x-api-key": key, "anthropic-version": "2023-06-01"], provider: "Claude"
            )
            return try AIWire.claudeText(json)
        case .openai:
            return try await chat(prompt, baseURL: settings.openaiBaseURL, key: key, model: settings.openaiModel,
                                  maxTokens: maxTokens, isOpenAI: !isCustomServer, provider: "OpenAI")
        case .openrouter:
            return try await chat(prompt, baseURL: "https://openrouter.ai/api/v1", key: key, model: "openrouter/free",
                                  maxTokens: maxTokens, isOpenAI: false, provider: "OpenRouter")
        }
    }

    private func chat(
        _ prompt: Prompt, baseURL: String, key: String, model: String, maxTokens: Int, isOpenAI: Bool, provider: String
    ) async throws -> String {
        let base = baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
        let body = AIWire.chatBody(prompt, model: model, maxTokens: maxTokens, isOpenAI: isOpenAI)
        let headers = key.isEmpty ? [:] : ["Authorization": "Bearer \(key)"]
        let json = try await send(body, to: "\(base)/chat/completions", headers: headers, provider: provider)
        return try AIWire.chatText(json, provider: provider)
    }

    private func send(
        _ body: [String: Any], to address: String, headers: [String: String], provider: String
    ) async throws -> [String: Any] {
        guard let url = URL(string: address) else { throw AIError("The \(provider) address isn't valid.") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 45
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError where error.code == .notConnectedToInternet {
            throw AIError("No internet connection. If you're using the keyboard, make sure Allow Full Access is on.")
        } catch let error as URLError where error.code == .timedOut {
            throw AIError("\(provider) took too long to answer. Try again.")
        } catch {
            throw AIError(error.localizedDescription)
        }

        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw AIError(AIWire.errorMessage(status: status, json: json, provider: provider))
        }
        return json
    }
}
