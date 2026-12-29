package dev.giraycoskun.spotmark.core

import java.net.URLEncoder
import java.util.Locale

/** Builds the Google Maps links and app URIs Spotmark hands off to Google Maps. */
object GoogleMapsNavigation {
    fun placeUrl(place: Place): String? {
        val items = mutableListOf("api" to "1")
        val coordinate = place.coordinate
        if (coordinate != null) {
            items += "query" to "${format(coordinate.latitude)},${format(coordinate.longitude)}"
        } else {
            val query = destinationText(place)
            if (query.isEmpty()) return null
            items += "query" to query
        }
        if (place.placeId.isNotBlank()) items += "query_place_id" to place.placeId.trim()
        return buildUrl("/maps/search/", items)
    }

    /** Directions handoff. This opens Google Maps with the place set as the destination. */
    fun navigationUrl(place: Place): String? {
        val items = mutableListOf("api" to "1")
        val coordinate = place.coordinate
        if (coordinate != null) {
            items += "destination" to "${format(coordinate.latitude)},${format(coordinate.longitude)}"
        } else {
            val destination = destinationText(place)
            if (destination.isEmpty()) return null
            items += "destination" to destination
        }
        if (place.placeId.isNotBlank()) items += "destination_place_id" to place.placeId.trim()
        items += "travelmode" to "driving"
        return buildUrl("/maps/dir/", items)
    }

    /** Android-only scheme that opens Google Maps directly in turn-by-turn navigation. */
    fun appNavigationUri(place: Place): String? {
        val coordinate = place.coordinate ?: return null
        return "google.navigation:q=${format(coordinate.latitude)},${format(coordinate.longitude)}&mode=d"
    }

    /** Android geo: URI that opens the place directly in Google Maps when coordinates exist. */
    fun appPlaceUri(place: Place): String? {
        val coordinate = place.coordinate ?: return null
        val pair = "${format(coordinate.latitude)},${format(coordinate.longitude)}"
        val label = URLEncoder.encode(place.name.trim(), "UTF-8").replace("+", "%20")
        return if (label.isEmpty()) "geo:$pair?q=$pair" else "geo:$pair?q=$pair($label)"
    }

    fun destinationText(place: Place): String {
        val name = place.name.trim()
        val city = place.city.trim()
        if (name.isNotEmpty() && city.isNotEmpty() && !TextNormalizer.fold(name).contains(TextNormalizer.fold(city))) {
            return "$name, $city"
        }
        if (name.isNotEmpty()) return name
        if (place.address.trim().isNotEmpty()) return place.address.trim()
        if (place.placeId.trim().isNotEmpty()) return "Google Maps place ${place.placeId.trim()}"
        return ""
    }

    private fun format(value: Double): String =
        String.format(Locale.US, "%.6f", value)

    private fun buildUrl(path: String, items: List<Pair<String, String>>): String {
        val query = items.joinToString("&") { (key, value) ->
            "${URLEncoder.encode(key, "UTF-8")}=${URLEncoder.encode(value, "UTF-8")}"
        }
        return "https://www.google.com$path?$query"
    }
}
