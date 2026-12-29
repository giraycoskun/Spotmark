package dev.giraycoskun.spotmark.ui

import android.app.Application
import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import dev.giraycoskun.spotmark.core.Category
import dev.giraycoskun.spotmark.core.ImportBatch
import dev.giraycoskun.spotmark.core.ImportSummary
import dev.giraycoskun.spotmark.core.ImportedPlace
import dev.giraycoskun.spotmark.core.MapsLinkResolver
import dev.giraycoskun.spotmark.core.ParsedPlaceLink
import dev.giraycoskun.spotmark.core.Place
import dev.giraycoskun.spotmark.core.PlaceSource
import dev.giraycoskun.spotmark.core.SampleLibrary
import dev.giraycoskun.spotmark.core.ShareSaveOutcome
import dev.giraycoskun.spotmark.core.SmartSuggestionConfig
import dev.giraycoskun.spotmark.core.SmartSuggestionPrompt
import dev.giraycoskun.spotmark.core.SmartSuggestions
import dev.giraycoskun.spotmark.core.SmartSuggestionsException
import dev.giraycoskun.spotmark.core.SpotmarkRepository
import dev.giraycoskun.spotmark.core.TakeoutImporter
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

sealed interface ShareState {
    data object None : ShareState
    data class Resolving(val id: Long) : ShareState
    data class Ready(val id: Long, val inputText: String, val resolution: ParsedPlaceLink) : ShareState
}

data class ShareDraft(
    val name: String,
    val city: String,
    val address: String,
    val note: String,
    val tags: List<String>,
    val categoryIds: List<String>,
    val latitude: Double?,
    val longitude: Double?,
    val placeId: String,
    val featureId: String,
    val featureKey: String,
    val sourceURL: String,
    val needsReview: Boolean
)

class SpotmarkViewModel(application: Application) : AndroidViewModel(application) {
    val prefs: SharedPreferences =
        application.getSharedPreferences(SmartSuggestions.PREFS_NAME, Context.MODE_PRIVATE)

    private val repository = SpotmarkRepository(
        file = File(application.filesDir, "spotmark/spotmark-catalog.json"),
        seedStarterCategories = true
    )

    var catalog by mutableStateOf(repository.catalog)
        private set
    var lastError by mutableStateOf<String?>(null)
        private set
    var shareState by mutableStateOf<ShareState>(ShareState.None)
        private set

    private var shareJob: Job? = null
    private var shareCounter = 0L

    private fun sync() {
        catalog = repository.catalog
        lastError = repository.lastError
    }

    fun reload() {
        repository.reload()
        sync()
    }

    // MARK: Seed sample data

    fun sampleBatch(includeEdgeCases: Boolean = false): ImportBatch {
        val files = SampleLibrary.bundledFiles(getApplication(), includeEdgeCases)
        return TakeoutImporter.buildBatch(files, PlaceSource.SAMPLE)
    }

    fun resetAll() {
        repository.resetAll()
        sync()
    }

    fun clearLastError() {
        lastError = null
    }

    // MARK: Import

    fun impact(batch: ImportBatch): ImportSummary = repository.impact(batch)

    fun importBatch(batch: ImportBatch): ImportSummary {
        val summary = repository.importBatch(batch)
        sync()
        return summary
    }

    // MARK: Share target

    fun startShare(rawText: String) {
        shareJob?.cancel()
        shareCounter += 1
        val id = shareCounter
        shareState = ShareState.Resolving(id)
        shareJob = viewModelScope.launch {
            val resolution = withContext(Dispatchers.IO) { MapsLinkResolver.resolve(rawText) }
            val current = shareState
            if (current is ShareState.Resolving && current.id == id) {
                shareState = ShareState.Ready(id, rawText, resolution)
            }
        }
    }

    fun dismissShare() {
        shareJob?.cancel()
        shareState = ShareState.None
    }

    fun saveShare(draft: ShareDraft): Result<ShareSaveOutcome> {
        val entry = ImportedPlace(
            name = draft.name.trim(),
            city = draft.city.trim(),
            address = draft.address.trim(),
            latitude = draft.latitude,
            longitude = draft.longitude,
            placeId = draft.placeId.trim(),
            featureId = draft.featureId.trim(),
            featureKey = draft.featureKey.trim(),
            sourceURL = draft.sourceURL.trim(),
            note = draft.note.trim(),
            tags = draft.tags,
            categoryNames = emptyList(),
            source = PlaceSource.SHARE,
            needsReview = draft.needsReview
        )
        val result = runCatching {
            val outcome = repository.saveSharedPlace(entry, draft.categoryIds)
            sync()
            shareState = ShareState.None
            outcome
        }
        if (result.isFailure) sync()
        return result
    }

    // MARK: Places

    fun addManualPlace(place: Place): Result<Place> {
        val result = runCatching { repository.addManualPlace(place) }
        if (result.isSuccess) sync()
        return result
    }

    fun updatePlace(place: Place): Result<Unit> {
        val result = runCatching { repository.updatePlace(place) }
        if (result.isSuccess) sync()
        return result
    }

    fun deletePlace(id: String) {
        repository.deletePlace(id)
        sync()
    }

    fun findPlaceByName(name: String): Place? {
        val key = dev.giraycoskun.spotmark.core.TextNormalizer.fold(name)
        return catalog.places.firstOrNull { dev.giraycoskun.spotmark.core.TextNormalizer.fold(it.name) == key }
            ?: catalog.places.firstOrNull { dev.giraycoskun.spotmark.core.TextNormalizer.fold(it.name).contains(key) }
    }

    // MARK: Categories

    fun categoryByName(name: String): Category? = repository.category(name)

    fun addCategory(name: String, colorHex: String? = null): Category? {
        val category = repository.addCategory(name, colorHex)
        sync()
        return category
    }

    fun updateCategory(category: Category) {
        repository.updateCategory(category)
        sync()
    }

    fun deleteCategory(id: String) {
        repository.deleteCategory(id)
        sync()
    }

    // MARK: Optional AI suggestions

    fun suggestCategories(
        prompt: SmartSuggestionPrompt,
        existingLists: List<String>,
        onResult: (Result<List<String>>) -> Unit
    ) {
        val config = SmartSuggestions.configured(getApplication())
        if (config == null) {
            onResult(Result.failure(SmartSuggestionsException("Smart suggestions are off. Turn them on in Settings → Smart categories.")))
            return
        }
        viewModelScope.launch {
            val result = withContext(Dispatchers.IO) {
                runCatching { requestSuggestions(config, prompt, existingLists) }
            }
            onResult(result)
        }
    }

    private fun requestSuggestions(
        config: SmartSuggestionConfig,
        prompt: SmartSuggestionPrompt,
        existingLists: List<String>
    ): List<String> {
        val urlString = SmartSuggestions.chatCompletionsUrl(config.baseUrl)
            ?: throw SmartSuggestionsException("The provider endpoint is not a valid URL. Check it in Settings → Smart categories.")
        val body = SmartSuggestions.buildRequestBody(prompt, existingLists, config.model)
        val connection = try {
            URL(urlString).openConnection() as HttpURLConnection
        } catch (_: Exception) {
            throw SmartSuggestionsException("The provider endpoint is not a valid URL. Check it in Settings → Smart categories.")
        }
        try {
            connection.requestMethod = "POST"
            connection.connectTimeout = 25_000
            connection.readTimeout = 25_000
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", "application/json")
            connection.setRequestProperty("Accept", "application/json")
            if (config.apiKey.isNotBlank()) {
                connection.setRequestProperty("Authorization", "Bearer ${config.apiKey.trim()}")
            }
            connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
            val code = connection.responseCode
            val stream = if (code in 200..299) connection.inputStream else connection.errorStream
            val text = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() } ?: ""
            if (code !in 200..299) {
                if (code == 401 || code == 403) {
                    throw SmartSuggestionsException("The provider rejected the API key (HTTP $code). Check your key and model in Settings.")
                }
                val detail = SmartSuggestions.extractErrorMessage(text)
                throw SmartSuggestionsException("The provider returned HTTP $code." + if (detail != null) " $detail" else "")
            }
            return SmartSuggestions.parseSuggestions(text)
        } catch (error: SmartSuggestionsException) {
            throw error
        } catch (error: Exception) {
            throw SmartSuggestionsException("Could not reach the provider: ${error.message ?: "network error"}")
        } finally {
            connection.disconnect()
        }
    }

    override fun onCleared() {
        shareJob?.cancel()
        super.onCleared()
    }
}
