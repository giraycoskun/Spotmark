package dev.giraycoskun.spotmark.core

import java.math.BigInteger
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import java.net.URLDecoder
import java.util.Locale

enum class LinkKind { PLACE, AMBIGUOUS, NOT_MAPS, ERROR }

data class ParsedPlaceLink(
    val kind: LinkKind,
    val name: String? = null,
    val city: String? = null,
    val address: String? = null,
    val latitude: Double? = null,
    val longitude: Double? = null,
    val placeId: String? = null,
    val featureId: String? = null,
    val featureKey: String? = null,
    val sourceURL: String? = null,
    val resolvedURL: String? = null,
    val message: String? = null,
    val isShortLink: Boolean = false
) {
    val coordinate: PlaceCoordinate?
        get() {
            val lat = latitude ?: return null
            val lng = longitude ?: return null
            return if (PlaceCoordinate.isValid(lat, lng)) PlaceCoordinate(lat, lng) else null
        }

    companion object {
        fun failure(
            kind: LinkKind,
            message: String,
            sourceURL: String? = null,
            isShortLink: Boolean = false
        ) = ParsedPlaceLink(kind = kind, message = message, sourceURL = sourceURL, isShortLink = isShortLink)
    }
}

object MapsLinkParser {
    private val googleHostPattern = Regex("^(?:(?:www|maps)\\.)?google\\.(?:[a-z]{2,3}|co\\.[a-z]{2}|com\\.[a-z]{2})$", RegexOption.IGNORE_CASE)
    private val urlRegex = Regex("https?://[^\\s<>\"]+")
    private val shortNoSchemeRegex = Regex("(?:maps\\.app\\.goo\\.gl|goo\\.gl/maps)/[^\\s<>\"]+", RegexOption.IGNORE_CASE)
    private val longNoSchemeRegex = Regex("(?:(?:www|maps)\\.)?google\\.[a-z.]+/maps[^\\s<>\"]*", RegexOption.IGNORE_CASE)
    private val shortCodeChars = Regex("^[A-Za-z0-9_-]{1,64}$")
    private val placePathRegex = Regex("/maps/place/([^/]+)", RegexOption.IGNORE_CASE)
    private val pinLatRegex = Regex("!3d(-?\\d{1,3}(?:\\.\\d+)?)")
    private val pinLngRegex = Regex("!4d(-?\\d{1,3}(?:\\.\\d+)?)")
    private val cameraRegex = Regex("@(-?\\d{1,3}(?:\\.\\d+)?),(-?\\d{1,3}(?:\\.\\d+)?)")
    private val ftidRegex = Regex("!1s(0x[0-9a-fA-F]+:0x[0-9a-fA-F]+)")
    private val placeIdRegex = Regex("(?:place_id:|!1s)(ChI[A-Za-z0-9_-]{8,})")
    private val trailingPunctuation = ".,;:!?)]}\"'"
    private val posix = Locale.ROOT

    fun extractUrl(text: String): String? {
        val trimmed = text.trim()
        // Apostrophes are valid inside URLs (for example "Molly Malone's"), so only quotes and
        // angle brackets stop a URL. Trailing sentence punctuation is stripped separately.
        urlRegex.find(trimmed)?.value?.let { return cleanExtractedUrl(it) }
        shortNoSchemeRegex.find(trimmed)?.value?.let { return cleanExtractedUrl("https://$it") }
        longNoSchemeRegex.find(trimmed)?.value?.let { return cleanExtractedUrl("https://$it") }
        return null
    }

    private fun cleanExtractedUrl(value: String): String {
        var result = value
        while (result.isNotEmpty() && result.last() in trailingPunctuation) result = result.dropLast(1)
        return result
    }

    private fun toUri(urlString: String): URI? {
        return try {
            URI(urlString.replace(" ", "%20"))
        } catch (_: Exception) {
            null
        }
    }

    fun canonicalShortLink(uri: URI): String? {
        val scheme = uri.scheme?.lowercase(Locale.ROOT) ?: return null
        if (scheme != "http" && scheme != "https") return null
        val host = uri.host?.lowercase(Locale.ROOT) ?: return null
        val segments = (uri.rawPath ?: "").split('/').filter { it.isNotEmpty() }
        if (host == "maps.app.goo.gl" && segments.size == 1 && shortCodeChars.matches(segments[0])) {
            return "https://maps.app.goo.gl/${segments[0]}"
        }
        if (host == "goo.gl" && segments.size == 2 && segments[0].equals("maps", ignoreCase = true) && shortCodeChars.matches(segments[1])) {
            return "https://goo.gl/maps/${segments[1]}"
        }
        return null
    }

    fun isShortLink(uri: URI): Boolean {
        val host = uri.host?.lowercase(Locale.ROOT) ?: ""
        return host == "maps.app.goo.gl" || (host == "goo.gl" && (uri.rawPath ?: "").lowercase(Locale.ROOT).startsWith("/maps"))
    }

    fun isGoogleMapsHost(uri: URI): Boolean {
        val host = uri.host?.lowercase(Locale.ROOT) ?: ""
        if (host == "maps.app.goo.gl" || host == "goo.gl") return true
        return googleHostPattern.matches(host)
    }

    fun isAllowedGoogleHost(uri: URI): Boolean {
        val scheme = uri.scheme?.lowercase(Locale.ROOT) ?: return false
        if (scheme != "http" && scheme != "https") return false
        return isGoogleMapsHost(uri)
    }

    fun featureKeyFromFeatureId(featureId: String): String? {
        val colon = featureId.lastIndexOf(':')
        if (colon < 0) return null
        var suffix = featureId.substring(colon + 1).lowercase(Locale.ROOT)
        if (suffix.startsWith("0x")) suffix = suffix.removePrefix("0x")
        return suffix.ifEmpty { null }
    }

    fun featureKeyFromCid(cid: String): String? {
        val trimmed = cid.trim().lowercase(Locale.ROOT)
        if (trimmed.isEmpty()) return null
        if (trimmed.contains(':')) return featureKeyFromFeatureId(trimmed)
        if (trimmed.startsWith("0x")) return trimmed.removePrefix("0x").ifEmpty { null }
        return try {
            BigInteger(trimmed, 10).toString(16)
        } catch (_: NumberFormatException) {
            null
        }
    }

    fun parse(rawInput: String): ParsedPlaceLink {
        val raw = rawInput.trim()
        val lower = raw.lowercase(Locale.ROOT)
        val looksLikeDirectUrl = lower.startsWith("http://") || lower.startsWith("https://")
        val extracted = if (looksLikeDirectUrl) raw else (extractUrl(raw) ?: raw)
        val normalized = normalizeUrlString(extracted)
        val uri = toUri(normalized)
        if (uri == null || uri.host.isNullOrEmpty() || (uri.scheme?.lowercase(Locale.ROOT) != "http" && uri.scheme?.lowercase(Locale.ROOT) != "https")) {
            return ParsedPlaceLink.failure(LinkKind.ERROR, "That does not look like a web link.")
        }
        if (isShortLink(uri)) {
            val source = canonicalShortLink(uri) ?: normalized
            return ParsedPlaceLink.failure(
                LinkKind.AMBIGUOUS,
                "This short link needs to be resolved before it can be saved.",
                sourceURL = source,
                isShortLink = true
            )
        }
        if (!isGoogleMapsHost(uri)) {
            return ParsedPlaceLink.failure(LinkKind.NOT_MAPS, "This is not a Google Maps link.")
        }
        return parseResolved(uri, normalized, null)
    }

    fun parseResolved(uri: URI, sourceURL: String, resolvedURL: String?): ParsedPlaceLink {
        val rawPath = uri.rawPath ?: ""
        val path = decodeMapsComponent(rawPath)
        val lowerPath = path.lowercase(Locale.ROOT)
        val absoluteEncoded = uri.toASCIIString()
        val items = parseQuery(uri.rawQuery)

        fun queryValue(names: List<String>): String? {
            for (name in names) {
                val found = items.firstOrNull { it.first.equals(name, ignoreCase = true) }?.second?.trim()
                if (!found.isNullOrEmpty()) return found
            }
            return null
        }

        fun failure(kind: LinkKind, message: String) = ParsedPlaceLink(
            kind = kind, sourceURL = sourceURL, resolvedURL = resolvedURL, message = message, isShortLink = false
        )

        if (isShortLink(uri)) {
            return failure(LinkKind.AMBIGUOUS, "This short link needs to be resolved before it can be saved.")
        }
        if (lowerPath.startsWith("/maps/contrib") || lowerPath.startsWith("/maps/placelists") || lowerPath.contains("/placelists/")) {
            return failure(LinkKind.AMBIGUOUS, "This link opens a list or contribution page, not one place. Add a place manually instead of guessing.")
        }
        if (lowerPath.startsWith("/maps/dir")) {
            return failure(LinkKind.AMBIGUOUS, "Directions links cover more than one place. Add a place manually instead of guessing.")
        }

        val queryText = queryValue(listOf("q", "query"))
        val llText = queryValue(listOf("ll"))
        val explicitPlaceId = queryValue(listOf("place_id", "query_place_id", "placeid"))
        val ftid = queryValue(listOf("ftid")) ?: ftidRegex.find(absoluteEncoded)?.groupValues?.getOrNull(1)
        val regexPlaceId = placeIdRegex.find(absoluteEncoded)?.groupValues?.getOrNull(1)
        val cid = queryValue(listOf("cid"))

        var pathName: String? = null
        var pathCoordinates: PlaceCoordinate? = null
        var pathPlaceId: String? = null
        var searchTail: String? = null
        var isPlacePath = false

        placePathRegex.find(path)?.let { match ->
            val segment = match.groupValues[1].trim()
            isPlacePath = true
            val coordinateCandidate = PlaceCoordinate.parseLatLng(segment)
            if (coordinateCandidate != null) {
                pathCoordinates = coordinateCandidate
                pathName = "Dropped pin"
            } else if (segment.startsWith("ChI") && !segment.contains(' ')) {
                pathPlaceId = segment
            } else if (segment.isNotEmpty()) {
                pathName = segment.trim()
            }
        }

        if (lowerPath.startsWith("/maps/search")) {
            val tail = path.drop("/maps/search".length).trim('/', ' ')
            if (tail.isNotEmpty()) {
                val coordinateTail = PlaceCoordinate.parseLatLng(tail)
                if (coordinateTail != null) {
                    pathCoordinates = coordinateTail
                    pathName = "Dropped pin"
                } else {
                    searchTail = tail
                }
            }
        }

        val explicitQueryPlaceId = explicitPlaceId ?: regexPlaceId ?: pathPlaceId
        val hasUniqueReference = explicitQueryPlaceId != null || ftid != null || cid != null

        // Coordinates: an explicit place pin (!3d!4d) beats the camera position, which beats a dropped-pin query.
        var coordinate = pathCoordinates
        if (coordinate == null) coordinate = pinCoordinates(absoluteEncoded)
        if (coordinate == null && queryText != null) coordinate = PlaceCoordinate.parseLatLng(queryText)
        if (coordinate == null && queryText != null) coordinate = PlaceCoordinate.parseLatLng(queryText.removePrefix("loc:"))
        if (coordinate == null && llText != null) coordinate = PlaceCoordinate.parseLatLng(llText)
        if (coordinate == null) coordinate = cameraCoordinates(rawPath)

        var name: String? = null
        var address: String? = null

        if (isPlacePath) {
            name = pathName
        } else if (lowerPath.startsWith("/maps/search")) {
            val tail = searchTail
            if (!tail.isNullOrEmpty()) {
                if (hasUniqueReference) {
                    name = tail
                } else {
                    return failure(LinkKind.AMBIGUOUS, "This is a Google Maps search, not one place. Add a place manually instead of guessing.")
                }
            } else if (!queryText.isNullOrEmpty() && PlaceCoordinate.parseLatLng(queryText) == null) {
                if (hasUniqueReference) {
                    name = queryText
                } else {
                    return failure(LinkKind.AMBIGUOUS, "This is a Google Maps search, not one place. Add a place manually instead of guessing.")
                }
            } else if (coordinate != null) {
                name = "Dropped pin"
            } else {
                return failure(LinkKind.AMBIGUOUS, "This Google Maps search does not identify one place.")
            }
        } else if (lowerPath.startsWith("/maps/@")) {
            if (!hasUniqueReference && coordinate == null) {
                return failure(LinkKind.AMBIGUOUS, "This link is a map view, not one place. Add a place manually instead of guessing.")
            }
            if (!queryText.isNullOrEmpty() && PlaceCoordinate.parseLatLng(queryText) == null) {
                name = queryText
            } else if (coordinate != null && ftid == null && cid == null && explicitQueryPlaceId == null) {
                name = "Dropped pin"
            }
        } else if (lowerPath.startsWith("/maps") || lowerPath.isEmpty() || lowerPath == "/") {
            if (!queryText.isNullOrEmpty() && PlaceCoordinate.parseLatLng(queryText) == null) {
                if (hasUniqueReference) {
                    name = queryText
                    address = queryText
                } else {
                    return failure(LinkKind.AMBIGUOUS, "This Google Maps link is a search, not one place. Add a place manually instead of guessing.")
                }
            } else if (coordinate != null) {
                name = "Dropped pin"
            } else if (ftid != null || cid != null || explicitQueryPlaceId != null) {
                name = null
            } else {
                return failure(LinkKind.AMBIGUOUS, "This Google Maps link does not identify one place. Add a place manually instead of guessing.")
            }
        } else {
            return failure(LinkKind.NOT_MAPS, "This is not a Google Maps place link.")
        }

        if (isPlacePath && name == null && !queryText.isNullOrEmpty() && PlaceCoordinate.parseLatLng(queryText) == null && hasUniqueReference) {
            name = queryText
            address = queryText
        }

        val featureId = ftid?.lowercase(Locale.ROOT)
        val featureKey = featureKeyFromFeatureId(ftid ?: "") ?: featureKeyFromCid(cid ?: "")
        val placeId = explicitQueryPlaceId?.trim()?.ifEmpty { null }

        if (name == null && pathPlaceId == null && placeId == null && !hasUniqueReference && coordinate == null) {
            return failure(LinkKind.AMBIGUOUS, "This link does not contain a place name, coordinates, or Place ID.")
        }
        val placeholderMessage = if (name == null) "Google Maps did not include a place name in this link. Add one before saving." else null
        val resolved = resolvedURL ?: uri.toASCIIString()
        return ParsedPlaceLink(
            kind = LinkKind.PLACE,
            name = name,
            address = address,
            latitude = coordinate?.latitude,
            longitude = coordinate?.longitude,
            placeId = placeId,
            featureId = featureId,
            featureKey = featureKey,
            sourceURL = sourceURL,
            resolvedURL = resolved.takeIf { it != sourceURL },
            message = placeholderMessage,
            isShortLink = toUri(sourceURL)?.let { isShortLink(it) } ?: false
        )
    }

    private fun normalizeUrlString(raw: String): String {
        val value = raw.trim()
        val lower = value.lowercase(Locale.ROOT)
        return if (!lower.startsWith("http://") && !lower.startsWith("https://")) "https://$value" else value
    }

    private fun decodeMapsComponent(encoded: String): String {
        return try {
            URLDecoder.decode(encoded, "UTF-8").trim()
        } catch (_: Exception) {
            encoded.replace('+', ' ').trim()
        }
    }

    private fun parseQuery(rawQuery: String?): List<Pair<String, String>> {
        if (rawQuery.isNullOrEmpty()) return emptyList()
        val result = mutableListOf<Pair<String, String>>()
        for (part in rawQuery.split('&')) {
            if (part.isEmpty()) continue
            val index = part.indexOf('=')
            val rawName = if (index >= 0) part.substring(0, index) else part
            val rawValue = if (index >= 0) part.substring(index + 1) else ""
            result += decodeQueryPart(rawName) to decodeQueryPart(rawValue)
        }
        return result
    }

    private fun decodeQueryPart(value: String): String {
        return try {
            URLDecoder.decode(value, "UTF-8")
        } catch (_: Exception) {
            value
        }
    }

    private fun pinCoordinates(encoded: String): PlaceCoordinate? {
        val lat = pinLatRegex.find(encoded)?.groupValues?.getOrNull(1)?.toDoubleOrNull() ?: return null
        val lng = pinLngRegex.find(encoded)?.groupValues?.getOrNull(1)?.toDoubleOrNull() ?: return null
        return if (PlaceCoordinate.isValid(lat, lng)) PlaceCoordinate(lat, lng) else null
    }

    private fun cameraCoordinates(rawPath: String): PlaceCoordinate? {
        val match = cameraRegex.find(rawPath) ?: return null
        val lat = match.groupValues.getOrNull(1)?.toDoubleOrNull() ?: return null
        val lng = match.groupValues.getOrNull(2)?.toDoubleOrNull() ?: return null
        return if (PlaceCoordinate.isValid(lat, lng)) PlaceCoordinate(lat, lng) else null
    }

    private fun formatUrl(url: URL): String = url.toExternalForm()
}

class ShortLinkException(message: String) : Exception(message)

object MapsLinkResolver {
    /**
     * Follows public `maps.app.goo.gl` / `goo.gl/maps` links and then parses the final Google
     * Maps URL. Call from a background dispatcher; it is intentionally blocking.
     */
    fun resolve(text: String): ParsedPlaceLink {
        val extracted = MapsLinkParser.extractUrl(text)
            ?: return ParsedPlaceLink.failure(
                LinkKind.NOT_MAPS,
                "No Google Maps link was found in the shared text. Add a name to save it manually."
            )
        val normalized = extracted.trim()
        val uri = try {
            URI(normalized.replace(" ", "%20"))
        } catch (_: Exception) {
            null
        }
        if (uri == null || uri.host.isNullOrEmpty() || (uri.scheme?.lowercase(Locale.ROOT) != "http" && uri.scheme?.lowercase(Locale.ROOT) != "https")) {
            return ParsedPlaceLink.failure(LinkKind.ERROR, "That does not look like a web link.")
        }
        val canonicalShort = MapsLinkParser.canonicalShortLink(uri)
        if (canonicalShort == null) {
            return MapsLinkParser.parse(normalized)
        }
        return try {
            val finalUrl = followShortLink(URL(canonicalShort))
            MapsLinkParser.parseResolved(URI(finalUrl.toExternalForm()), canonicalShort, finalUrl.toExternalForm())
        } catch (error: ShortLinkException) {
            ParsedPlaceLink.failure(LinkKind.ERROR, error.message ?: "The short link could not be resolved.", sourceURL = canonicalShort, isShortLink = true)
        } catch (error: Exception) {
            ParsedPlaceLink.failure(
                LinkKind.ERROR,
                "Could not reach the short-link service. Check your connection or add the place manually.",
                sourceURL = canonicalShort,
                isShortLink = true
            )
        }
    }

    private fun followShortLink(start: URL): URL {
        var current = start
        var hops = 0
        while (hops < 8) {
            hops += 1
            val currentUri = try {
                current.toURI()
            } catch (_: Exception) {
                throw ShortLinkException("The short link redirected to an invalid address.")
            }
            if (current.host.equals("consent.google.com", ignoreCase = true)) {
                current = consentContinueUrl(current) ?: throw ShortLinkException("The short link redirected outside Google Maps, so Spotmark stopped.")
                continue
            }
            if (!MapsLinkParser.isAllowedGoogleHost(currentUri)) {
                throw ShortLinkException("The short link redirected outside Google Maps, so Spotmark stopped.")
            }
            val connection = try {
                current.openConnection() as HttpURLConnection
            } catch (error: Exception) {
                throw ShortLinkException("Could not reach the short-link service. Check your connection or add the place manually.")
            }
            try {
                connection.instanceFollowRedirects = false
                connection.connectTimeout = 10_000
                connection.readTimeout = 10_000
                connection.requestMethod = "GET"
                connection.setRequestProperty("Accept", "text/html,application/xhtml+xml")
                connection.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 15) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36")
                val status = connection.responseCode
                when (status) {
                    in 300..399 -> {
                        val location = connection.getHeaderField("Location")
                        if (location.isNullOrBlank()) throw ShortLinkException("The short link did not point to a Google Maps page.")
                        val next = try {
                            URL(current, location)
                        } catch (_: Exception) {
                            throw ShortLinkException("The short link did not point to a Google Maps page.")
                        }
                        if (next.host.equals("consent.google.com", ignoreCase = true)) {
                            current = consentContinueUrl(next) ?: throw ShortLinkException("The short link redirected outside Google Maps, so Spotmark stopped.")
                        } else {
                            current = next
                        }
                    }
                    in 200..299 -> {
                        if (MapsLinkParser.isShortLink(currentUri) || !MapsLinkParser.isGoogleMapsHost(currentUri)) {
                            throw ShortLinkException("This short link did not expand to a Google Maps place.")
                        }
                        return current
                    }
                    404, 410 -> throw ShortLinkException("This short link is no longer active (HTTP $status).")
                    else -> throw ShortLinkException("Google Maps returned HTTP $status for this link.")
                }
            } catch (error: ShortLinkException) {
                throw error
            } catch (_: Exception) {
                throw ShortLinkException("Could not reach the short-link service. Check your connection or add the place manually.")
            } finally {
                connection.disconnect()
            }
        }
        throw ShortLinkException("The short link redirected too many times.")
    }

    private fun consentContinueUrl(url: URL): URL? {
        val query = url.query ?: return null
        val continueValue = query.split('&').mapNotNull { part ->
            val index = part.indexOf('=')
            if (index < 0) null else {
                val name = URLDecoder.decode(part.substring(0, index), "UTF-8")
                if (name == "continue") URLDecoder.decode(part.substring(index + 1), "UTF-8") else null
            }
        }.firstOrNull() ?: return null
        return try {
            val target = URI(continueValue.replace(" ", "%20"))
            if (MapsLinkParser.isAllowedGoogleHost(target)) target.toURL() else null
        } catch (_: Exception) {
            null
        }
    }
}
