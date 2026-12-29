package dev.giraycoskun.spotmark.core

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.net.URI
import java.util.Locale

data class SmartSuggestionConfig(
    val baseUrl: String,
    val model: String,
    val apiKey: String
)

data class SmartSuggestionPrompt(
    val name: String,
    val city: String,
    val address: String,
    val tags: List<String>,
    val note: String
)

class SmartSuggestionsException(message: String) : Exception(message)

/**
 * Optional smart category suggestions through any OpenAI-compatible chat completions endpoint.
 * The core app never calls a provider unless the user turns this on and taps Suggest.
 */
object SmartSuggestions {
    const val PREFS_NAME = "spotmark_prefs"
    const val ENABLED_KEY = "aiSuggestionsEnabled"
    const val ENDPOINT_KEY = "aiEndpoint"
    const val MODEL_KEY = "aiModel"
    const val API_KEY_KEY = "aiProviderApiKey"
    const val DEFAULT_ENDPOINT = "https://api.openai.com/v1"
    const val DEFAULT_MODEL = "gpt-4o-mini"
    const val INVALID_RESPONSE = "The provider returned a response Spotmark could not read."
    const val NO_SUGGESTIONS = "The provider did not return a usable list name."

    fun configured(context: Context): SmartSuggestionConfig? {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return configuredValues(
            enabled = prefs.getBoolean(ENABLED_KEY, false),
            endpoint = prefs.getString(ENDPOINT_KEY, DEFAULT_ENDPOINT) ?: DEFAULT_ENDPOINT,
            model = prefs.getString(MODEL_KEY, DEFAULT_MODEL) ?: DEFAULT_MODEL,
            apiKey = prefs.getString(API_KEY_KEY, "") ?: ""
        )
    }

    fun configuredValues(enabled: Boolean, endpoint: String, model: String, apiKey: String): SmartSuggestionConfig? {
        if (!enabled) return null
        val cleanEndpoint = endpoint.trim()
        val cleanModel = model.trim()
        if (cleanEndpoint.isEmpty() || cleanModel.isEmpty()) return null
        return SmartSuggestionConfig(cleanEndpoint, cleanModel, apiKey.trim())
    }

    fun chatCompletionsUrl(base: String): String? {
        var value = base.trim()
        if (value.isEmpty()) return null
        while (value.endsWith("/")) value = value.dropLast(1)
        if (!value.lowercase(Locale.ROOT).endsWith("/chat/completions")) value += "/chat/completions"
        return try {
            val uri = URI(value)
            val scheme = uri.scheme?.lowercase(Locale.ROOT)
            if ((scheme == "http" || scheme == "https") && !uri.host.isNullOrEmpty()) value else null
        } catch (_: Exception) {
            null
        }
    }

    fun buildRequestBody(prompt: SmartSuggestionPrompt, existingLists: List<String>, model: String): String {
        val systemPrompt =
            "You suggest short list names for saved places in an app called Spotmark. " +
                "Reply with JSON only, in the form {\"categories\":[\"...\"]}. Prefer 1-2 existing lists when they fit. " +
                "Otherwise suggest at most 2 new short list names of 1-3 words. Do not explain. Do not invent facts."
        val existing = if (existingLists.isEmpty()) "(none yet)" else existingLists.joinToString(", ")
        val userPrompt = buildString {
            append("Place: ${prompt.name}\n")
            append("City: ${prompt.city}\n")
            append("Address: ${prompt.address}\n")
            append("Tags: ${prompt.tags.joinToString(", ")}\n")
            append("Note: ${prompt.note}\n")
            append("Existing lists: $existing")
        }
        val messages = JSONArray()
            .put(JSONObject().put("role", "system").put("content", systemPrompt))
            .put(JSONObject().put("role", "user").put("content", userPrompt))
        return JSONObject()
            .put("model", model)
            .put("temperature", 0.2)
            .put("messages", messages)
            .toString()
    }

    fun parseSuggestions(responseText: String): List<String> {
        val root = try {
            JSONObject(responseText)
        } catch (_: Exception) {
            throw SmartSuggestionsException(INVALID_RESPONSE)
        }
        if (root.has("error") && !root.isNull("error")) {
            val message = root.optJSONObject("error")?.optString("message").orEmpty()
            throw SmartSuggestionsException(message.ifEmpty { "The provider returned an error." })
        }
        val content = root.optJSONArray("choices")
            ?.optJSONObject(0)
            ?.optJSONObject("message")
            ?.optString("content")
            ?.takeIf { it.isNotBlank() }
            ?: throw SmartSuggestionsException(INVALID_RESPONSE)
        return parseContent(content)
    }

    fun parseContent(rawContent: String): List<String> {
        var text = rawContent.trim()
        // Strip a fenced code block when a provider wraps its JSON.
        val firstFence = text.indexOf("```")
        if (firstFence >= 0) {
            val lastFence = text.lastIndexOf("```")
            if (lastFence > firstFence) {
                val inner = text.substring(firstFence + 3, lastFence).trim()
                val lines = inner.split('\n')
                text = if (lines.firstOrNull()?.trim()?.lowercase(Locale.ROOT)?.startsWith("json") == true) {
                    lines.drop(1).joinToString("\n").trim()
                } else {
                    inner
                }
            }
        }

        var rawCandidates: List<String> = emptyList()
        var parsedStructured = false
        val firstBrace = text.indexOf('{')
        val lastBrace = text.lastIndexOf('}')
        if (firstBrace >= 0 && lastBrace > firstBrace) {
            val parsed = runCatching { JSONObject(text.substring(firstBrace, lastBrace + 1)) }.getOrNull()
            val categories = parsed?.optJSONArray("categories")
            if (categories != null) {
                parsedStructured = true
                rawCandidates = (0 until categories.length()).mapNotNull { index ->
                    when (val value = categories.opt(index)) {
                        is String -> value
                        else -> null
                    }
                }
            }
        } else {
            val array = runCatching { JSONArray(text) }.getOrNull()
            if (array != null) {
                parsedStructured = true
                rawCandidates = (0 until array.length()).mapNotNull { index ->
                    when (val value = array.opt(index)) {
                        is String -> value
                        else -> null
                    }
                }
            }
        }
        // Only fall back to plain bullet/line parsing when the provider did not return JSON at all.
        if (!parsedStructured) {
            rawCandidates = text.split('\n', ',')
                .map { it.trim() }
                .filter { it.isNotEmpty() }
        }

        val result = mutableListOf<String>()
        val seen = HashSet<String>()
        for (raw in rawCandidates) {
            var name = raw.trim()
            while (name.isNotEmpty() && (name[0] in "-*•#" || name[0].isDigit() || name[0] == '.' || name[0] == ')')) {
                name = name.drop(1).trim()
            }
            name = name.trim('"', '\'', '`', '“', '”', '‘', '’')
            name = name.replace(Regex("\\s+"), " ").trim()
            while (name.endsWith(".") || name.endsWith(",")) name = name.dropLast(1)
            val words = name.split(' ').filter { it.isNotEmpty() }
            if (name.isEmpty() || name.length > 36 || words.size > 4) continue
            if (seen.add(TextNormalizer.fold(name))) result += name
            if (result.size == 3) break
        }
        if (result.isEmpty()) throw SmartSuggestionsException(NO_SUGGESTIONS)
        return result
    }

    /** Pulls the provider's error message from a non-2xx response body, if present. */
    fun extractErrorMessage(responseText: String): String? {
        val root = runCatching { JSONObject(responseText) }.getOrNull() ?: return null
        return root.optJSONObject("error")?.optString("message")?.takeIf { it.isNotBlank() }
    }
}
