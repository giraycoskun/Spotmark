package dev.giraycoskun.spotmark.core

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Local, deterministic fuzzy search. Every query token must match the place; better field
 * matches rank higher. Typo tolerance is one edit for short words and two for long words.
 */
object FuzzySearch {
    data class Hit(val place: Place, val score: Double)

    private data class WeightedField(val text: String, val weight: Double)

    fun rank(places: List<Place>, categories: List<Category>, query: String): List<Place> =
        search(places, categories, query).map { it.place }

    fun search(places: List<Place>, categories: List<Category>, query: String): List<Hit> {
        val tokens = TextNormalizer.tokens(query)
        if (tokens.isEmpty()) {
            return places.sortedByDescending { it.createdAt }.map { Hit(it, 0.0) }
        }

        val hits = mutableListOf<Hit>()
        for (place in places) {
            val fields = fieldsFor(place, categories)
            var total = 0.0
            var allTokensMatched = true
            for (token in tokens) {
                var best = 0.0
                for (field in fields) {
                    val local = fieldScore(token, field.text)
                    if (local > 0) best = max(best, local * field.weight)
                }
                if (best == 0.0) {
                    allTokensMatched = false
                    break
                }
                total += best
            }
            if (allTokensMatched) hits += Hit(place, total / tokens.size)
        }

        return hits.sortedWith { lhs, rhs ->
            if (abs(lhs.score - rhs.score) > 0.000_001) return@sortedWith rhs.score.compareTo(lhs.score)
            val leftName = TextNormalizer.phrase(lhs.place.name)
            val rightName = TextNormalizer.phrase(rhs.place.name)
            if (leftName != rightName) return@sortedWith leftName.compareTo(rightName)
            rhs.place.updatedAt.compareTo(lhs.place.updatedAt)
        }
    }

    private fun fieldsFor(place: Place, categories: List<Category>): List<WeightedField> {
        val categoryNames = place.categoryIds.mapNotNull { id -> categories.firstOrNull { it.id == id }?.name }
        val fields = mutableListOf(
            WeightedField(place.name, 4.0),
            WeightedField(place.city, 2.6),
            WeightedField(place.address, 1.5),
            WeightedField(place.tags.joinToString(" "), 3.0),
            WeightedField(categoryNames.joinToString(" "), 2.2),
            WeightedField(place.note, 1.6),
            WeightedField(place.importedNote, 1.2)
        )
        if (place.placeId.isNotEmpty()) fields += WeightedField(place.placeId, 0.9)
        if (place.featureId.isNotEmpty()) fields += WeightedField(place.featureId, 0.5)
        return fields
    }

    /** Scores one folded token against one field. Zero means the token does not match. */
    fun fieldScore(token: String, rawField: String): Double {
        val text = TextNormalizer.phrase(rawField)
        if (token.isEmpty() || text.isEmpty()) return 0.0
        val words = text.split(' ').filter { it.isNotEmpty() }

        if (text == token) return 1.5
        if (token in words) return 1.4
        if (text.startsWith(token)) return 1.25
        if (words.any { it.startsWith(token) }) return 1.2
        if (text.contains(token)) return 1.0

        if (token.length < 4) return 0.0
        val maxDistance = if (token.length >= 7) 2 else 1
        var bestDistance = Int.MAX_VALUE
        for (word in words) {
            if (abs(word.length - token.length) <= maxDistance) {
                bestDistance = min(bestDistance, damerauLevenshtein(token, word))
            }
        }
        if (bestDistance <= maxDistance) {
            return 0.95 - bestDistance.toDouble() / (token.length + 1)
        }

        val density = subsequenceDensity(token, text)
        return if (density != null && density >= 0.65) 0.55 + 0.2 * density else 0.0
    }

    fun damerauLevenshtein(lhs: String, rhs: String): Int {
        val a = lhs.toCharArray()
        val b = rhs.toCharArray()
        if (a.isEmpty()) return b.size
        if (b.isEmpty()) return a.size
        val dp = Array(a.size + 1) { IntArray(b.size + 1) }
        for (i in 0..a.size) dp[i][0] = i
        for (j in 0..b.size) dp[0][j] = j
        for (i in 1..a.size) {
            for (j in 1..b.size) {
                val cost = if (a[i - 1] == b[j - 1]) 0 else 1
                var value = min(min(dp[i - 1][j] + 1, dp[i][j - 1] + 1), dp[i - 1][j - 1] + cost)
                if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
                    value = min(value, dp[i - 2][j - 2] + 1)
                }
                dp[i][j] = value
            }
        }
        return dp[a.size][b.size]
    }

    /** Returns how tightly the token's characters appear as a subsequence of the field (0...1). */
    fun subsequenceDensity(token: String, text: String): Double? {
        val needle = token.toCharArray()
        val haystack = text.toCharArray()
        if (needle.isEmpty() || haystack.isEmpty()) return null
        val positions = mutableListOf<Int>()
        var needleIndex = 0
        for (index in haystack.indices) {
            if (haystack[index] == needle[needleIndex]) {
                positions += index
                needleIndex += 1
                if (needleIndex == needle.size) break
            }
        }
        if (needleIndex != needle.size) return null
        val first = positions.firstOrNull() ?: return null
        val last = positions.lastOrNull() ?: return null
        val span = last - first + 1
        return needle.size.toDouble() / span
    }
}
