import XCTest
@testable import Spotmark

final class SmartSuggestionsTests: XCTestCase {
    func testChatCompletionsURLNormalizesBaseEndpoints() {
        XCTAssertEqual(SmartSuggestions.chatCompletionsURL(from: "https://api.openai.com/v1/")?.absoluteString, "https://api.openai.com/v1/chat/completions")
        XCTAssertEqual(SmartSuggestions.chatCompletionsURL(from: "https://api.openai.com/v1/chat/completions")?.absoluteString, "https://api.openai.com/v1/chat/completions")
        XCTAssertEqual(SmartSuggestions.chatCompletionsURL(from: "http://localhost:11434/v1")?.absoluteString, "http://localhost:11434/v1/chat/completions")
        XCTAssertNil(SmartSuggestions.chatCompletionsURL(from: "ftp://example.com/v1"))
        XCTAssertNil(SmartSuggestions.chatCompletionsURL(from: "not a url"))
        XCTAssertNil(SmartSuggestions.chatCompletionsURL(from: "   "))
    }

    func testBuildRequestIncludesModelAuthAndPromptContext() throws {
        let config = SmartSuggestionConfig(baseURL: "https://provider.example/v1", model: "test-model", apiKey: "sk-test")
        let prompt = SmartSuggestionPrompt(name: "Miradouro", city: "Lisboa", address: "Rua da Graça", tags: ["viewpoint", "sunset"], note: "Go before dusk")
        let request = try SmartSuggestions.buildRequest(prompt: prompt, existingLists: ["Favorites", "Outdoors"], config: config)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.absoluteString, "https://provider.example/v1/chat/completions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer sk-test")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
        XCTAssertEqual(body["model"] as? String, "test-model")
        XCTAssertEqual(body["temperature"] as? Double ?? -1, 0.2, accuracy: 0.0001)
        let messages = try XCTUnwrap(body["messages"] as? [[String: String]])
        XCTAssertEqual(messages.count, 2)
        XCTAssertEqual(messages[0]["role"], "system")
        XCTAssertTrue(messages[0]["content"]?.contains("JSON") == true)
        XCTAssertEqual(messages[1]["role"], "user")
        let user = try XCTUnwrap(messages[1]["content"])
        XCTAssertTrue(user.contains("Place: Miradouro"))
        XCTAssertTrue(user.contains("City: Lisboa"))
        XCTAssertTrue(user.contains("Tags: viewpoint, sunset"))
        XCTAssertTrue(user.contains("Note: Go before dusk"))
        XCTAssertTrue(user.contains("Existing lists: Favorites, Outdoors"))
    }

    func testBuildRequestOmitsAuthorizationForLocalKeylessProviders() throws {
        let config = SmartSuggestionConfig(baseURL: "http://localhost:11434/v1", model: "llama3.2", apiKey: "")
        let request = try SmartSuggestions.buildRequest(
            prompt: SmartSuggestionPrompt(name: "A", city: "", address: "", tags: [], note: ""),
            existingLists: [],
            config: config
        )
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
        let messages = try XCTUnwrap(body["messages"] as? [[String: String]])
        XCTAssertTrue(messages[1]["content"]?.contains("Existing lists: (none yet)") == true)
    }

    func testParseSuggestionsReadsChoiceContentAndCleansNames() throws {
        let response: [String: Any] = [
            "choices": [[
                "message": [
                    "role": "assistant",
                    "content": "```json\n{\"categories\":[\"Food & drink\",\"food & drink\",\"1. Lisbon favorites\",\"A list name that is far too many words for a compact tag\",\"  Nightlife  \"]}\n```"
                ]
            ]]
        ]
        let data = try JSONSerialization.data(withJSONObject: response)
        let suggestions = try SmartSuggestions.parseSuggestions(from: data)
        XCTAssertEqual(suggestions, ["Food & drink", "Lisbon favorites", "Nightlife"])
    }

    func testParseContentHandlesBulletLinesAndCapsAtThree() throws {
        let content = "- Coffee\n2. Bakeries\n• Sunset spots\nExtra fourth"
        XCTAssertEqual(try SmartSuggestions.parseContent(content), ["Coffee", "Bakeries", "Sunset spots"])
    }

    func testParseContentErrorsOnEmptyOrUnusableAnswer() {
        XCTAssertThrowsError(try SmartSuggestions.parseContent("   ")) { error in
            XCTAssertEqual(error as? SmartSuggestionsError, .noSuggestions)
        }
        XCTAssertThrowsError(try SmartSuggestions.parseContent("{\"categories\":[]}")) { error in
            XCTAssertEqual(error as? SmartSuggestionsError, .noSuggestions)
        }
        XCTAssertThrowsError(try SmartSuggestions.parseContent("{\"categories\":[\"This suggestion is definitely too many words to be a short list name\"]}")) { error in
            XCTAssertEqual(error as? SmartSuggestionsError, .noSuggestions)
        }
    }

    func testParseSuggestionsSurfacesProviderErrorMessage() throws {
        let data = try JSONSerialization.data(withJSONObject: ["error": ["message": "Incorrect API key provided"]])
        XCTAssertThrowsError(try SmartSuggestions.parseSuggestions(from: data)) { error in
            guard case let SmartSuggestionsError.http(code, message)? = error as? SmartSuggestionsError else {
                return XCTFail("Expected http error, got \(error)")
            }
            XCTAssertEqual(code, 400)
            XCTAssertEqual(message, "Incorrect API key provided")
        }
    }

    func testParseSuggestionsRejectsMalformedEnvelope() {
        XCTAssertThrowsError(try SmartSuggestions.parseSuggestions(from: Data("{\"choices\":[]}".utf8))) { error in
            XCTAssertEqual(error as? SmartSuggestionsError, .invalidResponse)
        }
    }

    func testConfigurationRequiresEnabledFlag() {
        let suiteName = "spotmark.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set("https://api.openai.com/v1", forKey: SmartSuggestions.endpointDefaultsKey)
        defaults.set("gpt-4o-mini", forKey: SmartSuggestions.modelDefaultsKey)
        XCTAssertNil(SmartSuggestions.configuredFromDefaults(defaults))
        defaults.set(true, forKey: SmartSuggestions.enabledDefaultsKey)
        let config = SmartSuggestions.configuredFromDefaults(defaults)
        XCTAssertEqual(config?.baseURL, "https://api.openai.com/v1")
        XCTAssertEqual(config?.model, "gpt-4o-mini")
        defaults.set("   ", forKey: SmartSuggestions.modelDefaultsKey)
        XCTAssertNil(SmartSuggestions.configuredFromDefaults(defaults))
    }
}
