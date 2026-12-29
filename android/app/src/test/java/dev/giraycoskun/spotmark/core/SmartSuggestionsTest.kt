package dev.giraycoskun.spotmark.core

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SmartSuggestionsTest {
    @Test
    fun chatCompletionsUrlNormalizesBaseEndpoints() {
        assertEquals("https://api.openai.com/v1/chat/completions", SmartSuggestions.chatCompletionsUrl("https://api.openai.com/v1/"))
        assertEquals("https://api.openai.com/v1/chat/completions", SmartSuggestions.chatCompletionsUrl("https://api.openai.com/v1/chat/completions"))
        assertEquals("http://localhost:11434/v1/chat/completions", SmartSuggestions.chatCompletionsUrl("http://localhost:11434/v1"))
        assertNull(SmartSuggestions.chatCompletionsUrl("ftp://example.com/v1"))
        assertNull(SmartSuggestions.chatCompletionsUrl("not a url"))
        assertNull(SmartSuggestions.chatCompletionsUrl("   "))
    }

    @Test
    fun buildRequestBodyIncludesModelAndPromptContext() {
        val prompt = SmartSuggestionPrompt(
            name = "Miradouro", city = "Lisboa", address = "Rua da Graça",
            tags = listOf("viewpoint", "sunset"), note = "Go before dusk"
        )
        val body = JSONObject(SmartSuggestions.buildRequestBody(prompt, listOf("Favorites", "Outdoors"), "test-model"))
        assertEquals("test-model", body.getString("model"))
        assertEquals(0.2, body.getDouble("temperature"), 0.0001)
        val messages = body.getJSONArray("messages")
        assertEquals(2, messages.length())
        assertEquals("system", messages.getJSONObject(0).getString("role"))
        assertTrue(messages.getJSONObject(0).getString("content").contains("JSON"))
        assertEquals("user", messages.getJSONObject(1).getString("role"))
        val user = messages.getJSONObject(1).getString("content")
        assertTrue(user.contains("Place: Miradouro"))
        assertTrue(user.contains("City: Lisboa"))
        assertTrue(user.contains("Tags: viewpoint, sunset"))
        assertTrue(user.contains("Note: Go before dusk"))
        assertTrue(user.contains("Existing lists: Favorites, Outdoors"))

        val empty = JSONObject(SmartSuggestions.buildRequestBody(prompt.copy(name = "A"), emptyList(), "m"))
        assertTrue(empty.getJSONArray("messages").getJSONObject(1).getString("content").contains("Existing lists: (none yet)"))
    }

    @Test
    fun parseSuggestionsReadsChoiceContentAndCleansNames() {
        val response = JSONObject()
            .put(
                "choices", org.json.JSONArray().put(
                    JSONObject().put(
                        "message", JSONObject().put("role", "assistant")
                            .put(
                                "content",
                                "```json\n{\"categories\":[\"Food & drink\",\"food & drink\",\"1. Lisbon favorites\",\"A list name that is far too many words for a compact tag\",\"  Nightlife  \"]}\n```"
                            )
                    )
                )
            )
            .toString()
        assertEquals(listOf("Food & drink", "Lisbon favorites", "Nightlife"), SmartSuggestions.parseSuggestions(response))
    }

    @Test
    fun parseContentHandlesBulletLinesAndCapsAtThree() {
        assertEquals(
            listOf("Coffee", "Bakeries", "Sunset spots"),
            SmartSuggestions.parseContent("- Coffee\n2. Bakeries\n• Sunset spots\nExtra fourth")
        )
    }

    @Test
    fun parseContentErrorsOnEmptyOrUnusableAnswer() {
        assertEquals(SmartSuggestions.NO_SUGGESTIONS, runCatching { SmartSuggestions.parseContent("   ") }.exceptionOrNull()?.message)
        assertEquals(SmartSuggestions.NO_SUGGESTIONS, runCatching { SmartSuggestions.parseContent("{\"categories\":[]}") }.exceptionOrNull()?.message)
        assertEquals(
            SmartSuggestions.NO_SUGGESTIONS,
            runCatching { SmartSuggestions.parseContent("{\"categories\":[\"This suggestion is definitely too many words to be a short list name\"]}") }.exceptionOrNull()?.message
        )
    }

    @Test
    fun parseSuggestionsSurfacesProviderErrorMessageAndRejectsMalformedEnvelope() {
        val errorBody = "{\"error\":{\"message\":\"Incorrect API key provided\"}}"
        assertEquals("Incorrect API key provided", runCatching { SmartSuggestions.parseSuggestions(errorBody) }.exceptionOrNull()?.message)
        assertEquals("Incorrect API key provided", SmartSuggestions.extractErrorMessage(errorBody))
        assertEquals(
            SmartSuggestions.INVALID_RESPONSE,
            runCatching { SmartSuggestions.parseSuggestions("{\"choices\":[]}") }.exceptionOrNull()?.message
        )
        assertEquals(SmartSuggestions.INVALID_RESPONSE, runCatching { SmartSuggestions.parseSuggestions("not json") }.exceptionOrNull()?.message)
    }

    @Test
    fun configurationRequiresEnabledFlagAndNonBlankFields() {
        assertNull(SmartSuggestions.configuredValues(false, "https://api.openai.com/v1", "gpt-4o-mini", "k"))
        val config = SmartSuggestions.configuredValues(true, " https://api.openai.com/v1 ", " gpt-4o-mini ", " sk-test ")
        assertEquals("https://api.openai.com/v1", config?.baseUrl)
        assertEquals("gpt-4o-mini", config?.model)
        assertEquals("sk-test", config?.apiKey)
        assertNull(SmartSuggestions.configuredValues(true, "https://api.openai.com/v1", "   ", "k"))
        assertNull(SmartSuggestions.configuredValues(true, "   ", "gpt-4o-mini", "k"))
    }
}
