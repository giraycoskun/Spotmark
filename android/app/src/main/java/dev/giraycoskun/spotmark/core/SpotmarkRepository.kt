package dev.giraycoskun.spotmark.core

import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.Locale
import java.util.UUID

data class ImportSummary(val added: Int, val merged: Int)

enum class ShareSaveOutcome { ADDED, MERGED }

sealed class StoreException(message: String) : Exception(message) {
    object EmptyName : StoreException("Add a place name before saving.")
    object InvalidCoordinates : StoreException("Enter both latitude and longitude, or leave both empty.")
    object MissingPlace : StoreException("That place is no longer in the library.")
    object DuplicateCategory : StoreException("Another list already uses that name.")
}

class SpotmarkRepository(
    private val file: File,
    private val seedStarterCategories: Boolean = true
) {
    var catalog: Catalog = Catalog()
        private set
    var lastError: String? = null
        private set

    init {
        load(createIfMissing = true)
    }

    fun reload() = load(createIfMissing = false)

    // MARK: Persistence

    private fun load(createIfMissing: Boolean) {
        if (file.exists() && file.length() > 0) {
            try {
                val decoded = catalogFromJson(JSONObject(file.readText(Charsets.UTF_8)))
                catalog = sanitize(decoded)
                return
            } catch (_: Exception) {
                val backup = File(file.parentFile, "spotmark-catalog.corrupt-${System.currentTimeMillis()}.json")
                runCatching { file.copyTo(backup, overwrite = true) }
                runCatching { file.delete() }
                lastError = "The saved catalog could not be read and was backed up before starting fresh."
            }
        }
        if (!createIfMissing) {
            if (catalog.places.isEmpty() && catalog.categories.isEmpty()) {
                catalog = Catalog(categories = if (seedStarterCategories) CategoryPalette.makeStarterCategories() else emptyList())
            }
            return
        }
        catalog = Catalog(categories = if (seedStarterCategories) CategoryPalette.makeStarterCategories() else emptyList())
        persist()
    }

    private fun sanitize(decoded: Catalog): Catalog {
        val seen = HashSet<String>()
        val categories = decoded.categories.filter { category ->
            val key = TextNormalizer.fold(category.name)
            key.isNotEmpty() && seen.add(key)
        }
        val ids = categories.map { it.id }.toSet()
        val places = decoded.places.map { place ->
            val cleaned = place.copy(
                tags = Place.uniqueTags(place.tags),
                categoryIds = place.categoryIds.filter { it in ids }
            )
            if (cleaned.importedNote.isEmpty() && cleaned.note.isNotEmpty() &&
                cleaned.source != PlaceSource.MANUAL && cleaned.source != PlaceSource.SHARE
            ) {
                cleaned.copy(importedNote = cleaned.note)
            } else {
                cleaned
            }
        }
        return Catalog(schemaVersion = decoded.schemaVersion, places = places, categories = categories)
    }

    private fun persist() {
        try {
            file.parentFile?.mkdirs()
            val text = catalogToJson(catalog).toString(2)
            val temp = File(file.parentFile, "${file.name}.tmp")
            temp.writeText(text, Charsets.UTF_8)
            if (file.exists()) file.delete()
            if (!temp.renameTo(file)) {
                file.writeText(text, Charsets.UTF_8)
                temp.delete()
            }
            lastError = null
        } catch (error: Exception) {
            lastError = "Could not save Spotmark data: ${error.message ?: "unknown error"}"
        }
    }

    private fun catalogToJson(catalog: Catalog): JSONObject {
        val root = JSONObject()
        root.put("schemaVersion", Catalog.CURRENT_SCHEMA_VERSION)
        val places = JSONArray()
        for (place in catalog.places) places.put(placeToJson(place))
        val categories = JSONArray()
        for (category in catalog.categories) {
            categories.put(
                JSONObject()
                    .put("id", category.id)
                    .put("name", category.name)
                    .put("colorHex", category.colorHex)
                    .put("createdAt", category.createdAt)
            )
        }
        root.put("places", places)
        root.put("categories", categories)
        return root
    }

    private fun placeToJson(place: Place): JSONObject {
        val obj = JSONObject()
        obj.put("id", place.id)
        obj.put("name", place.name)
        obj.put("city", place.city)
        obj.put("address", place.address)
        obj.put("latitude", place.latitude ?: JSONObject.NULL)
        obj.put("longitude", place.longitude ?: JSONObject.NULL)
        obj.put("placeId", place.placeId)
        obj.put("featureId", place.featureId)
        obj.put("featureKey", place.featureKey)
        obj.put("sourceURL", place.sourceURL)
        obj.put("note", place.note)
        obj.put("importedNote", place.importedNote)
        obj.put("tags", JSONArray(place.tags))
        obj.put("categoryIds", JSONArray(place.categoryIds))
        obj.put("createdAt", place.createdAt)
        obj.put("updatedAt", place.updatedAt)
        obj.put("source", place.source.name)
        obj.put("needsReview", place.needsReview)
        return obj
    }

    private fun catalogFromJson(root: JSONObject): Catalog {
        val categories = mutableListOf<Category>()
        root.optJSONArray("categories")?.let { array ->
            for (index in 0 until array.length()) {
                val obj = array.optJSONObject(index) ?: continue
                val id = obj.optString("id")
                val name = obj.optString("name").trim()
                if (id.isEmpty() || name.isEmpty()) continue
                categories += Category(
                    id = id,
                    name = name,
                    colorHex = obj.optString("colorHex").ifEmpty { CategoryPalette.colorHex(name) },
                    createdAt = obj.optLong("createdAt", System.currentTimeMillis())
                )
            }
        }
        val places = mutableListOf<Place>()
        root.optJSONArray("places")?.let { array ->
            for (index in 0 until array.length()) {
                val obj = array.optJSONObject(index) ?: continue
                val id = obj.optString("id").ifEmpty { UUID.randomUUID().toString() }
                val source = runCatching { PlaceSource.valueOf(obj.optString("source")) }.getOrDefault(PlaceSource.MANUAL)
                places += Place(
                    id = id,
                    name = obj.optString("name"),
                    city = obj.optString("city"),
                    address = obj.optString("address"),
                    latitude = nullableDouble(obj, "latitude"),
                    longitude = nullableDouble(obj, "longitude"),
                    placeId = obj.optString("placeId"),
                    featureId = obj.optString("featureId"),
                    featureKey = obj.optString("featureKey"),
                    sourceURL = obj.optString("sourceURL"),
                    note = obj.optString("note"),
                    importedNote = obj.optString("importedNote"),
                    tags = stringArray(obj.optJSONArray("tags")),
                    categoryIds = stringArray(obj.optJSONArray("categoryIds")),
                    createdAt = obj.optLong("createdAt", System.currentTimeMillis()),
                    updatedAt = obj.optLong("updatedAt", System.currentTimeMillis()),
                    source = source,
                    needsReview = obj.optBoolean("needsReview", false)
                )
            }
        }
        return Catalog(
            schemaVersion = root.optInt("schemaVersion", Catalog.CURRENT_SCHEMA_VERSION),
            places = places,
            categories = categories
        )
    }

    private fun nullableDouble(obj: JSONObject, key: String): Double? {
        if (!obj.has(key) || obj.isNull(key)) return null
        val value = obj.optDouble(key, Double.NaN)
        return value.takeIf { it.isFinite() }
    }

    private fun stringArray(array: JSONArray?): List<String> {
        if (array == null) return emptyList()
        return (0 until array.length()).mapNotNull { array.optString(it).takeIf { value -> value.isNotEmpty() } }
    }

    // MARK: Lookups

    fun category(named: String): Category? {
        val key = TextNormalizer.fold(named)
        return catalog.categories.firstOrNull { TextNormalizer.fold(it.name) == key }
    }

    fun categoryForId(id: String): Category? = catalog.categoryFor(id)

    fun place(id: String): Place? = catalog.places.firstOrNull { it.id == id }

    /** Adds a category to the in-memory catalog when missing. Callers decide when to persist. */
    fun ensureCategory(rawName: String, colorHex: String? = null, now: Long = System.currentTimeMillis()): Category? {
        val name = rawName.trim()
        if (name.isEmpty()) return null
        category(named = name)?.let { return it }
        val category = Category(
            id = UUID.randomUUID().toString(),
            name = name,
            colorHex = colorHex ?: CategoryPalette.colorHex(name),
            createdAt = now
        )
        catalog.categories = catalog.categories + category
        return category
    }

    // MARK: Duplicate matching and merging

    private fun sourceKey(raw: String): String {
        var value = raw.trim().lowercase(Locale.ROOT)
        while (value.endsWith("/")) value = value.dropLast(1)
        return value
    }

    private fun duplicateIndex(incoming: ImportedPlace): Int? {
        if (incoming.placeId.isNotEmpty()) {
            val index = catalog.places.indexOfFirst { it.placeId == incoming.placeId }
            if (index >= 0) return index
        }
        if (incoming.featureKey.isNotEmpty()) {
            val index = catalog.places.indexOfFirst { it.featureKey == incoming.featureKey }
            if (index >= 0) return index
        }
        val incomingKey = sourceKey(incoming.sourceURL)
        if (incomingKey.isNotEmpty()) {
            val index = catalog.places.indexOfFirst { sourceKey(it.sourceURL) == incomingKey }
            if (index >= 0) return index
        }
        val incomingName = incoming.normalizedName
        if (incomingName.isNotEmpty()) {
            val incomingCoordinate = incoming.coordinate
            if (incomingCoordinate != null) {
                val index = catalog.places.indexOfFirst { place ->
                    TextNormalizer.phrase(place.name) == incomingName &&
                        place.coordinate?.let { it.distanceMeters(incomingCoordinate) <= 30 } == true
                }
                if (index >= 0) return index
            }
            // Name-only rows (no URL, IDs or coordinates) still merge with an identical name-only place.
            if (incomingCoordinate == null && incoming.placeId.isEmpty() && incoming.featureKey.isEmpty() && incomingKey.isEmpty()) {
                val index = catalog.places.indexOfFirst { place ->
                    TextNormalizer.phrase(place.name) == incomingName &&
                        place.coordinate == null &&
                        place.placeId.isEmpty() &&
                        place.featureKey.isEmpty() &&
                        sourceKey(place.sourceURL).isEmpty()
                }
                if (index >= 0) return index
            }
        }
        return null
    }

    private fun makePlace(incoming: ImportedPlace, categoryIds: List<String>, now: Long): Place {
        val note = incoming.note.trim()
        val coordinate = incoming.coordinate
        return Place(
            id = UUID.randomUUID().toString(),
            name = incoming.name.trim(),
            city = incoming.city.trim(),
            address = incoming.address.trim(),
            latitude = coordinate?.latitude,
            longitude = coordinate?.longitude,
            placeId = incoming.placeId.trim(),
            featureId = incoming.featureId.trim(),
            featureKey = incoming.featureKey.trim(),
            sourceURL = incoming.sourceURL.trim(),
            note = note,
            importedNote = note,
            tags = Place.uniqueTags(incoming.tags),
            categoryIds = categoryIds,
            createdAt = now,
            updatedAt = now,
            source = incoming.source,
            needsReview = incoming.needsReview
        )
    }

    private fun merge(existing: Place, incoming: ImportedPlace, categoryIds: List<String>, now: Long): Place {
        val merged = existing.copy(tags = existing.tags.toList(), categoryIds = existing.categoryIds.toList())
        if (merged.name.trim().isEmpty()) merged.name = incoming.name.trim()
        if (merged.city.trim().isEmpty()) merged.city = incoming.city.trim()
        if (merged.address.trim().isEmpty()) merged.address = incoming.address.trim()
        if (!merged.hasCoordinates) {
            incoming.coordinate?.let {
                merged.latitude = it.latitude
                merged.longitude = it.longitude
            }
        }
        if (merged.placeId.trim().isEmpty()) merged.placeId = incoming.placeId.trim()
        if (merged.featureId.trim().isEmpty()) merged.featureId = incoming.featureId.trim()
        if (merged.featureKey.trim().isEmpty()) merged.featureKey = incoming.featureKey.trim()
        if (merged.sourceURL.trim().isEmpty()) merged.sourceURL = incoming.sourceURL.trim()

        val incomingNote = incoming.note.trim()
        if (incomingNote.isNotEmpty()) {
            val wasEdited = merged.noteWasEdited
            val combinedImported = ImportedPlace.appendNote(merged.importedNote, incomingNote)
            merged.importedNote = combinedImported
            merged.note = if (wasEdited) ImportedPlace.appendNote(merged.note, incomingNote) else combinedImported
        }
        merged.tags = Place.uniqueTags(merged.tags + incoming.tags)
        val ids = merged.categoryIds.toMutableList()
        val existingCategoryIds = catalog.categories.map { it.id }.toSet()
        for (id in categoryIds) {
            if (id in existingCategoryIds && id !in ids) ids += id
        }
        merged.categoryIds = ids
        merged.needsReview = merged.needsReview && incoming.needsReview
        merged.updatedAt = now
        return merged
    }

    // MARK: Import

    fun impact(batch: ImportBatch): ImportSummary {
        var added = 0
        var merged = 0
        for (entry in batch.places) {
            if (duplicateIndex(entry) != null) merged += 1 else added += 1
        }
        return ImportSummary(added, merged)
    }

    fun importBatch(batch: ImportBatch, now: Long = System.currentTimeMillis()): ImportSummary {
        var added = 0
        var merged = 0
        val places = catalog.places.toMutableList()
        for (entry in batch.places) {
            val categoryIds = ImportedPlace.uniqueNames(entry.categoryNames).mapNotNull { name ->
                ensureCategory(name, null, now)?.id
            }
            // ensureCategory may have appended categories to catalog; keep local `places` consistent.
            val existingIndex = duplicateIndex(entry)
            if (existingIndex != null) {
                val source = if (existingIndex < places.size) places[existingIndex] else catalog.places[existingIndex]
                val mergedPlace = merge(source, entry, categoryIds, now)
                if (existingIndex < places.size) places[existingIndex] = mergedPlace else catalog.places = catalog.places.toMutableList().also { it[existingIndex] = mergedPlace }
                merged += 1
            } else {
                places += makePlace(entry, categoryIds, now)
                added += 1
            }
        }
        catalog.places = places
        persist()
        return ImportSummary(added, merged)
    }

    // MARK: Sharing and manual editing

    @Throws(StoreException::class)
    fun saveSharedPlace(entry: ImportedPlace, categoryIds: List<String>, now: Long = System.currentTimeMillis()): ShareSaveOutcome {
        val name = entry.name.trim()
        if (name.isEmpty()) throw StoreException.EmptyName
        val cleaned = entry.copy(
            name = name,
            city = entry.city.trim(),
            address = entry.address.trim(),
            placeId = entry.placeId.trim(),
            featureId = entry.featureId.trim(),
            featureKey = entry.featureKey.trim(),
            sourceURL = entry.sourceURL.trim(),
            note = entry.note.trim(),
            tags = entry.tags.toList(),
            categoryNames = entry.categoryNames.toList()
        )
        val validCategoryIds = categoryIds.filter { catalog.categoryFor(it) != null }
        val index = duplicateIndex(cleaned)
        if (index != null) {
            val places = catalog.places.toMutableList()
            places[index] = merge(places[index], cleaned, validCategoryIds, now)
            catalog.places = places
            persist()
            return ShareSaveOutcome.MERGED
        }
        catalog.places = catalog.places + makePlace(cleaned, validCategoryIds, now)
        persist()
        return ShareSaveOutcome.ADDED
    }

    @Throws(StoreException::class)
    fun addManualPlace(place: Place): Place {
        val cleaned = place.copy(tags = place.tags.toList(), categoryIds = place.categoryIds.toList())
        cleaned.name = place.name.trim()
        if (cleaned.name.isEmpty()) throw StoreException.EmptyName
        if ((cleaned.latitude == null) != (cleaned.longitude == null)) throw StoreException.InvalidCoordinates
        val now = System.currentTimeMillis()
        cleaned.tags = Place.uniqueTags(place.tags)
        cleaned.categoryIds = place.categoryIds.filter { catalog.categoryFor(it) != null }
        cleaned.updatedAt = now
        if (cleaned.createdAt <= 0) cleaned.createdAt = now
        cleaned.needsReview = false
        catalog.places = catalog.places + cleaned
        persist()
        return cleaned
    }

    @Throws(StoreException::class)
    fun updatePlace(place: Place) {
        val index = catalog.places.indexOfFirst { it.id == place.id }
        if (index < 0) throw StoreException.MissingPlace
        val cleaned = place.copy(tags = place.tags.toList(), categoryIds = place.categoryIds.toList())
        cleaned.name = place.name.trim()
        if (cleaned.name.isEmpty()) throw StoreException.EmptyName
        if ((cleaned.latitude == null) != (cleaned.longitude == null)) throw StoreException.InvalidCoordinates
        cleaned.tags = Place.uniqueTags(place.tags)
        cleaned.categoryIds = place.categoryIds.filter { catalog.categoryFor(it) != null }
        cleaned.updatedAt = System.currentTimeMillis()
        cleaned.needsReview = false
        val places = catalog.places.toMutableList()
        places[index] = cleaned
        catalog.places = places
        persist()
    }

    fun deletePlace(id: String) {
        catalog.places = catalog.places.filter { it.id != id }
        persist()
    }

    // MARK: Categories and reset

    fun addCategory(rawName: String, colorHex: String? = null): Category? {
        val category = ensureCategory(rawName, colorHex)
        persist()
        return category
    }

    fun updateCategory(category: Category) {
        val index = catalog.categories.indexOfFirst { it.id == category.id }
        if (index < 0) return
        val name = category.name.trim()
        if (name.isEmpty()) return
        if (catalog.categories.any { it.id != category.id && TextNormalizer.fold(it.name) == TextNormalizer.fold(name) }) return
        val categories = catalog.categories.toMutableList()
        categories[index] = category.copy(name = name)
        catalog.categories = categories
        persist()
    }

    fun deleteCategory(id: String) {
        catalog.categories = catalog.categories.filter { it.id != id }
        catalog.places = catalog.places.map { place ->
            if (id in place.categoryIds) place.copy(categoryIds = place.categoryIds.filter { it != id }) else place
        }
        persist()
    }

    fun resetAll() {
        catalog = Catalog(categories = CategoryPalette.makeStarterCategories())
        persist()
    }
}
