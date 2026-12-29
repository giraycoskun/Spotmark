package dev.giraycoskun.spotmark.core

import java.text.Normalizer
import java.util.Locale
import java.util.UUID
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

object TextNormalizer {
    private val combiningMarks = Regex("\\p{InCombiningDiacriticalMarks}+")
    private val tokenSplit = Regex("[^\\p{L}\\p{N}]+")

    /** Case- and diacritic-insensitive text used for search keys and duplicate checks. */
    fun fold(value: String): String {
        var text = Normalizer.normalize(value, Normalizer.Form.NFD)
        text = combiningMarks.replace(text, "").lowercase(Locale.ROOT)
        val replacements = listOf(
            "ı" to "i", "ß" to "ss", "æ" to "ae", "œ" to "oe",
            "ø" to "o", "đ" to "d", "ł" to "l"
        )
        for ((needle, replacement) in replacements) {
            text = text.replace(needle, replacement)
        }
        return text
    }

    fun tokens(value: String): List<String> = fold(value).split(tokenSplit).filter { it.isNotEmpty() }

    fun phrase(value: String): String = tokens(value).joinToString(" ")
}

enum class PlaceSource(val label: String) {
    MANUAL("Added manually"),
    SHARE("Shared to Spotmark"),
    TAKEOUT_CSV("Google Takeout list"),
    TAKEOUT_JSON("Google Takeout saved places"),
    SAMPLE("Sample library")
}

data class Category(
    val id: String,
    val name: String,
    val colorHex: String,
    val createdAt: Long
)

data class Place(
    var id: String = UUID.randomUUID().toString(),
    var name: String,
    var city: String = "",
    var address: String = "",
    var latitude: Double? = null,
    var longitude: Double? = null,
    var placeId: String = "",
    var featureId: String = "",
    var featureKey: String = "",
    var sourceURL: String = "",
    var note: String = "",
    var importedNote: String = "",
    var tags: List<String> = emptyList(),
    var categoryIds: List<String> = emptyList(),
    var createdAt: Long = System.currentTimeMillis(),
    var updatedAt: Long = System.currentTimeMillis(),
    var source: PlaceSource = PlaceSource.MANUAL,
    var needsReview: Boolean = false
) {
    val coordinate: PlaceCoordinate?
        get() {
            val lat = latitude ?: return null
            val lng = longitude ?: return null
            return if (PlaceCoordinate.isValid(lat, lng)) PlaceCoordinate(lat, lng) else null
        }

    val hasCoordinates: Boolean get() = coordinate != null

    /** Metadata the user can fill in from the detail editor. */
    val missingMetadataLabels: List<String>
        get() {
            val labels = mutableListOf<String>()
            if (name.isBlank()) labels += "name"
            if (city.isBlank()) labels += "city"
            if (!hasCoordinates) labels += "coordinates"
            if (placeId.isBlank()) labels += "Place ID"
            if (sourceURL.isBlank()) labels += "link"
            return labels
        }

    val displayLocation: String
        get() = when {
            city.isNotBlank() && address.isNotBlank() ->
                if (address.contains(city, ignoreCase = true)) address else "$city · $address"
            city.isNotBlank() -> city
            else -> address
        }

    val noteWasEdited: Boolean get() = importedNote.isNotEmpty() && note != importedNote

    companion object {
        fun cleanTag(raw: String): String = raw.trim().trim('#').trim()

        fun uniqueTags(tags: List<String>): List<String> {
            val seen = HashSet<String>()
            val result = mutableListOf<String>()
            for (tag in tags) {
                val clean = cleanTag(tag)
                if (clean.isEmpty()) continue
                if (seen.add(TextNormalizer.fold(clean))) result += clean
            }
            return result
        }

        fun splitTags(text: String): List<String> =
            uniqueTags(text.split(',', ';', '\n'))
    }
}

data class PlaceCoordinate(val latitude: Double, val longitude: Double) {
    fun distanceMeters(to: PlaceCoordinate): Double {
        val earthRadius = 6_371_000.0
        val lat1 = latitude * Math.PI / 180
        val lat2 = to.latitude * Math.PI / 180
        val dLat = (to.latitude - latitude) * Math.PI / 180
        val dLng = (to.longitude - longitude) * Math.PI / 180
        val a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLng / 2) * sin(dLng / 2)
        return earthRadius * 2 * atan2(sqrt(a), sqrt(1 - a))
    }

    companion object {
        fun isValid(latitude: Double, longitude: Double): Boolean {
            if (!latitude.isFinite() || !longitude.isFinite()) return false
            if (latitude !in -90.0..90.0 || longitude !in -180.0..180.0) return false
            // Takeout has a known bug that exports missing positions as [0, 0].
            if (kotlin.math.abs(latitude) < 0.000_001 && kotlin.math.abs(longitude) < 0.000_001) return false
            return true
        }

        fun parseLatLng(text: String): PlaceCoordinate? {
            val parts = text.split(',').map { it.trim() }
            if (parts.size != 2) return null
            val lat = parts[0].toDoubleOrNull() ?: return null
            val lng = parts[1].toDoubleOrNull() ?: return null
            return if (isValid(lat, lng)) PlaceCoordinate(lat, lng) else null
        }
    }
}

data class Catalog(
    var schemaVersion: Int = 1,
    var places: List<Place> = emptyList(),
    var categories: List<Category> = emptyList()
) {
    fun categoryFor(id: String): Category? = categories.firstOrNull { it.id == id }

    fun categoriesFor(place: Place): List<Category> = place.categoryIds.mapNotNull { categoryFor(it) }

    fun allTags(): List<String> =
        Place.uniqueTags(places.flatMap { it.tags }).sortedWith(String.CASE_INSENSITIVE_ORDER)

    companion object {
        const val CURRENT_SCHEMA_VERSION = 1
    }
}

object CategoryPalette {
    /** Shared palette used on both platforms. Colors are warm and readable on the paper background. */
    val colors: List<String> = listOf(
        "#D9552A", "#1F6F63", "#C28A1A", "#5773C7",
        "#B54D77", "#5E8C4A", "#7A5BA6", "#2F7E9E"
    )

    val starter: List<Pair<String, String>> = listOf(
        "Want to go" to "#D9552A",
        "Favorites" to "#B54D77",
        "Food & drink" to "#C28A1A",
        "Outdoors" to "#5E8C4A"
    )

    /**
     * Stable colors for the starter lists and Takeout's starred list, so the two most common
     * lists never collide visually. Everything else gets a deterministic FNV-1a palette color.
     */
    val preferredNameColors: Map<String, String> = mapOf(
        "want to go" to "#D9552A",
        "favorites" to "#B54D77",
        "food & drink" to "#C28A1A",
        "outdoors" to "#5E8C4A",
        "starred places" to "#5773C7"
    )

    fun makeStarterCategories(now: Long = System.currentTimeMillis()): List<Category> =
        starter.map { (name, colorHex) -> Category(UUID.randomUUID().toString(), name, colorHex, now) }

    /** FNV-1a over the folded name keeps color choices deterministic across iOS and Android. */
    fun colorHex(forName: String): String {
        val key = TextNormalizer.fold(forName).trim()
        preferredNameColors[key]?.let { return it }
        var hash: UInt = 2_166_136_261u
        for (byte in key.toByteArray(Charsets.UTF_8)) {
            hash = hash xor byte.toUInt()
            hash *= 16_777_619u
        }
        return colors[(hash % colors.size.toUInt()).toInt()]
    }
}
