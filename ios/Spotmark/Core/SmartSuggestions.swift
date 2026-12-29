import Foundation
import Security

struct SmartSuggestionConfig: Equatable, Sendable {
    let baseURL: String
    let model: String
    let apiKey: String
}

struct SmartSuggestionPrompt: Equatable, Sendable {
    let name: String
    let city: String
    let address: String
    let tags: [String]
    let note: String
}

enum APIKeyStore {
    private static let service = "dev.giraycoskun.spotmark.ai"
    private static let account = "provider-api-key"

    static func read() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else { return "" }
        return value
    }

    static func write(_ value: String) {
        let lookup: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(lookup as CFDictionary)
        guard !value.isEmpty, let data = value.data(using: .utf8) else { return }
        var item = lookup
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }
}

enum SmartSuggestionsError: LocalizedError, Equatable {
    case notConfigured
    case invalidEndpoint
    case http(Int, String)
    case invalidResponse
    case noSuggestions
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Smart suggestions are off. Turn them on in Settings → Smart categories."
        case .invalidEndpoint:
            return "The provider endpoint is not a valid URL. Check it in Settings → Smart categories."
        case .http(let code, let message):
            if code == 401 || code == 403 {
                return "The provider rejected the API key (HTTP \(code)). Check your key and model in Settings."
            }
            let detail = message.isEmpty ? "" : " \(message)"
            return "The provider returned HTTP \(code).\(detail)"
        case .invalidResponse:
            return "The provider returned a response Spotmark could not read."
        case .noSuggestions:
            return "The provider did not return a usable list name."
        case .transport(let message):
            return "Could not reach the provider: \(message)"
        }
    }
}

/// Optional smart category suggestions through any OpenAI-compatible chat completions endpoint.
/// The core app never calls a provider unless the user turns this on and taps Suggest.
enum SmartSuggestions {
    static let enabledDefaultsKey = "aiSuggestionsEnabled"
    static let endpointDefaultsKey = "aiEndpoint"
    static let modelDefaultsKey = "aiModel"
    static let defaultEndpoint = "https://api.openai.com/v1"
    static let defaultModel = "gpt-4o-mini"

    static func configuredFromDefaults(_ defaults: UserDefaults = .standard) -> SmartSuggestionConfig? {
        guard defaults.bool(forKey: enabledDefaultsKey) else { return nil }
        let endpoint = (defaults.string(forKey: endpointDefaultsKey) ?? defaultEndpoint).trimmed
        let model = (defaults.string(forKey: modelDefaultsKey) ?? defaultModel).trimmed
        guard !endpoint.isEmpty, !model.isEmpty else { return nil }
        return SmartSuggestionConfig(baseURL: endpoint, model: model, apiKey: APIKeyStore.read())
    }

    static func chatCompletionsURL(from base: String) -> URL? {
        var value = base.trimmed
        guard !value.isEmpty else { return nil }
        while value.hasSuffix("/") { value.removeLast() }
        if !value.lowercased().hasSuffix("/chat/completions") {
            value += "/chat/completions"
        }
        guard let url = URL(string: value), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", let host = url.host, !host.isEmpty else {
            return nil
        }
        return url
    }

    static func buildRequest(
        prompt: SmartSuggestionPrompt,
        existingLists: [String],
        config: SmartSuggestionConfig
    ) throws -> URLRequest {
        guard let url = chatCompletionsURL(from: config.baseURL) else {
            throw SmartSuggestionsError.invalidEndpoint
        }
        let systemPrompt = """
        You suggest short list names for saved places in an app called Spotmark. \
        Reply with JSON only, in the form {"categories":["..."]}. Prefer 1-2 existing lists when they fit. \
        Otherwise suggest at most 2 new short list names of 1-3 words. Do not explain. Do not invent facts.
        """
        let existing = existingLists.isEmpty ? "(none yet)" : existingLists.joined(separator: ", ")
        let userPrompt = """
        Place: \(prompt.name)
        City: \(prompt.city)
        Address: \(prompt.address)
        Tags: \(prompt.tags.joined(separator: ", "))
        Note: \(prompt.note)
        Existing lists: \(existing)
        """
        let body: [String: Any] = [
            "model": config.model,
            "temperature": 0.2,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userPrompt]
            ]
        ]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if !config.apiKey.trimmed.isEmpty {
            request.setValue("Bearer \(config.apiKey.trimmed)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        return request
    }

    static func parseSuggestions(from responseData: Data) throws -> [String] {
        guard let root = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any] else {
            throw SmartSuggestionsError.invalidResponse
        }
        if let error = root["error"] as? [String: Any] {
            let message = (error["message"] as? String) ?? ""
            throw SmartSuggestionsError.http(400, message)
        }
        guard let choices = root["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw SmartSuggestionsError.invalidResponse
        }
        return try parseContent(content)
    }

    static func parseContent(_ content: String) throws -> [String] {
        var rawCandidates: [String] = []
        var text = content.trimmed
        // Strip a fenced code block when a provider wraps its JSON.
        if let fenceStart = text.range(of: "```"), let fenceEnd = text.range(of: "```", range: fenceStart.upperBound..<text.endIndex) {
            let inner = String(text[fenceStart.upperBound..<fenceEnd.lowerBound])
            let lines = inner.split(whereSeparator: \.isNewline)
            text = lines.first?.lowercased().hasPrefix("json") == true
                ? lines.dropFirst().joined(separator: "\n")
                : inner.trimmed
        }
        if let firstBrace = text.firstIndex(of: "{"), let lastBrace = text.lastIndex(of: "}"), firstBrace < lastBrace,
           let data = String(text[firstBrace...lastBrace]).data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let categories = object["categories"] as? [Any] {
            rawCandidates = categories.compactMap { $0 as? String }
        } else if let data = text.data(using: .utf8),
                  let array = try? JSONSerialization.jsonObject(with: data) as? [Any] {
            rawCandidates = array.compactMap { $0 as? String }
        } else {
            rawCandidates = text
                .components(separatedBy: CharacterSet(charactersIn: "\n,"))
                .map { $0.trimmed }
                .filter { !$0.isEmpty }
        }

        var result: [String] = []
        var seen = Set<String>()
        for raw in rawCandidates {
            var name = raw.trimmed
            // Remove list markers such as "- ", "1. ", "• " and wrapping quotes.
            while let first = name.first, "-*•#".contains(first) || first.isNumber || first == "." || first == ")" {
                name.removeFirst()
                name = name.trimmed
            }
            name = name.trimmingCharacters(in: CharacterSet(charactersIn: "\"'`“”‘’"))
            name = name.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmed
            while name.hasSuffix(".") || name.hasSuffix(",") { name.removeLast() }
            let words = name.split(separator: " ")
            guard !name.isEmpty, name.count <= 36, words.count <= 4 else { continue }
            let key = TextNormalizer.fold(name)
            if seen.insert(key).inserted {
                result.append(name)
            }
            if result.count == 3 { break }
        }
        guard !result.isEmpty else { throw SmartSuggestionsError.noSuggestions }
        return result
    }

    static func suggest(
        prompt: SmartSuggestionPrompt,
        existingLists: [String],
        config: SmartSuggestionConfig,
        session: URLSession = .shared
    ) async throws -> [String] {
        let request = try buildRequest(prompt: prompt, existingLists: existingLists, config: config)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw SmartSuggestionsError.transport(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw SmartSuggestionsError.invalidResponse }
        guard (200...299).contains(http.statusCode) else {
            var message = ""
            if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let error = object["error"] as? [String: Any],
               let value = error["message"] as? String {
                message = value
            }
            throw SmartSuggestionsError.http(http.statusCode, message)
        }
        return try parseSuggestions(from: data)
    }
}
