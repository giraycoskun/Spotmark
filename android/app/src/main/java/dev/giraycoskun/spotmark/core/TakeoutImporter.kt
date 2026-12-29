package dev.giraycoskun.spotmark.core

import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.util.Locale

class ImportFile(val name: String, val data: ByteArray)

data class ImportedPlace(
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
    var tags: List<String> = emptyList(),
    var categoryNames: List<String> = emptyList(),
    var source: PlaceSource = PlaceSource.TAKEOUT_CSV,
    var needsReview: Boolean = false
) {
    val coordinate: PlaceCoordinate?
        get() {
            val lat = latitude ?: return null
            val lng = longitude ?: return null
            return if (PlaceCoordinate.isValid(lat, lng)) PlaceCoordinate(lat, lng) else null
        }

    val normalizedName: String get() = TextNormalizer.phrase(name)

    val sourceKey: String
        get() {
            var value = sourceURL.trim().lowercase(Locale.ROOT)
            while (value.endsWith("/")) value = value.dropLast(1)
            return value
        }

    fun matches(other: ImportedPlace): Boolean {
        if (placeId.isNotEmpty() && placeId == other.placeId) return true
        if (featureKey.isNotEmpty() && featureKey == other.featureKey) return true
        if (sourceKey.isNotEmpty() && sourceKey == other.sourceKey) return true
        if (normalizedName.isNotEmpty() && normalizedName == other.normalizedName) {
            val left = coordinate
            val right = other.coordinate
            if (left != null && right != null && left.distanceMeters(right) <= 30) return true
            if (coordinate == null && other.coordinate == null &&
                placeId.isEmpty() && other.placeId.isEmpty() &&
                featureKey.isEmpty() && other.featureKey.isEmpty() &&
                sourceKey.isEmpty() && other.sourceKey.isEmpty()
            ) {
                return true
            }
        }
        return false
    }

    fun merge(incoming: ImportedPlace) {
        if (name.isEmpty()) name = incoming.name
        if (city.isEmpty()) city = incoming.city
        if (address.isEmpty()) address = incoming.address
        if (coordinate == null && incoming.coordinate != null) {
            latitude = incoming.latitude
            longitude = incoming.longitude
        }
        if (placeId.isEmpty()) placeId = incoming.placeId
        if (featureId.isEmpty()) featureId = incoming.featureId
        if (featureKey.isEmpty()) featureKey = incoming.featureKey
        if (sourceURL.isEmpty()) sourceURL = incoming.sourceURL
        note = appendNote(note, incoming.note)
        tags = Place.uniqueTags(tags + incoming.tags)
        categoryNames = uniqueNames(categoryNames + incoming.categoryNames)
        needsReview = needsReview && incoming.needsReview
    }

    companion object {
        fun appendNote(existing: String, incoming: String): String {
            val left = existing.trim()
            val right = incoming.trim()
            if (right.isEmpty()) return left
            if (left.isEmpty()) return right
            if (left.equals(right, ignoreCase = true)) return left
            if (left.contains(right, ignoreCase = true)) return left
            return "$left\n$right"
        }

        fun uniqueNames(names: List<String>): List<String> {
            val seen = HashSet<String>()
            val result = mutableListOf<String>()
            for (name in names) {
                val clean = name.trim()
                if (clean.isEmpty()) continue
                if (seen.add(TextNormalizer.fold(clean))) result += clean
            }
            return result
        }
    }
}

data class ImportBatch(
    val places: List<ImportedPlace>,
    val issues: List<String>,
    val fileNames: List<String>,
    val rawRows: Int,
    val mergedInBatch: Int,
    val skippedRows: Int
) {
    val categoryNames: List<String>
        get() = ImportedPlace.uniqueNames(places.flatMap { it.categoryNames })
}

data class FileParseResult(
    val places: List<ImportedPlace>,
    val issues: List<String>,
    val rawRows: Int,
    val skippedRows: Int
)

object TakeoutImporter {
    fun buildBatch(files: List<ImportFile>, sourceOverride: PlaceSource? = null): ImportBatch {
        val places = mutableListOf<ImportedPlace>()
        val issues = mutableListOf<String>()
        val fileNames = mutableListOf<String>()
        var rawRows = 0
        var skippedRows = 0
        var totalEntries = 0
        for (file in files) {
            fileNames += file.name
            val result = parseFile(file.name, file.data)
            rawRows += result.rawRows
            skippedRows += result.skippedRows
            issues += result.issues
            for (rawEntry in result.places) {
                val entry = rawEntry.copy(tags = rawEntry.tags.toList(), categoryNames = rawEntry.categoryNames.toList())
                if (sourceOverride != null) entry.source = sourceOverride
                totalEntries += 1
                val index = places.indexOfFirst { it.matches(entry) }
                if (index >= 0) places[index].merge(entry) else places += entry
            }
        }
        return ImportBatch(
            places = places,
            issues = issues,
            fileNames = fileNames,
            rawRows = rawRows,
            mergedInBatch = maxOf(0, totalEntries - places.size),
            skippedRows = skippedRows
        )
    }

    fun parseFile(rawName: String, data: ByteArray): FileParseResult {
        val baseName = fileNameWithoutExtension(rawName)
        var text = String(data, Charsets.UTF_8)
        if (text.startsWith("\uFEFF")) text = text.removePrefix("\uFEFF")
        val trimmed = text.trim()
        if (trimmed.isEmpty()) {
            return FileParseResult(emptyList(), listOf("$baseName: the file is empty."), 0, 0)
        }
        return if (trimmed.startsWith("{") || trimmed.startsWith("[")) {
            parseJson(trimmed, baseName)
        } else {
            parseCsv(text, baseName)
        }
    }

    fun fileNameWithoutExtension(name: String): String {
        val last = name.substringAfterLast('/')
        val base = last.substringBeforeLast('.', missingDelimiterValue = last).trim()
        return base.ifEmpty { "Imported" }
    }

    // MARK: CSV

    fun parseCsv(text: String, baseName: String): FileParseResult {
        val rows = CSV.parse(text).filter { row -> row.any { it.trim().isNotEmpty() } }
        val header = rows.firstOrNull()
        if (header == null || header.size < 2) {
            return FileParseResult(emptyList(), listOf("$baseName: no CSV table was found."), 0, 0)
        }
        val dataRows = rows.drop(1)
        val columns = CsvColumns(header, dataRows)
        val urlCol = columns.urlIndex
            ?: return FileParseResult(
                emptyList(),
                listOf("$baseName: no URL column was found; export a Saved list CSV from Google Takeout."),
                dataRows.size,
                dataRows.size
            )

        val places = mutableListOf<ImportedPlace>()
        val issues = mutableListOf<String>()
        var skipped = 0
        val listName = baseName

        for ((offset, rawRow) in dataRows.withIndex()) {
            var row = rawRow.toMutableList()
            val extra = row.size - header.size
            if (extra > 0 && urlCol + extra < row.size && row[urlCol].trim().lowercase(Locale.ROOT).startsWith("http")) {
                val joined = (urlCol..urlCol + extra).joinToString(",") { row[it].trim() }
                row = (row.subList(0, urlCol) + joined + row.drop(urlCol + extra + 1)).toMutableList()
            }

            fun cell(index: Int?): String {
                if (index == null || index !in row.indices) return ""
                return row[index].trim()
            }

            val rawUrl = cell(columns.urlIndex)
            val rawTitle = cell(columns.titleIndex)
            val rawNote = cell(columns.noteIndex)
            val rawComment = cell(columns.commentIndex)
            val rawAddress = cell(columns.addressIndex)
            val rawTags = cell(columns.tagsIndex)

            val link: ParsedPlaceLink? = if (rawUrl.isNotEmpty()) {
                MapsLinkParser.extractUrl(rawUrl)?.let { MapsLinkParser.parse(it) }
                    ?: ParsedPlaceLink.failure(LinkKind.NOT_MAPS, "The URL cell is not a web link.")
            } else {
                null
            }

            var name = rawTitle
            if (name.isEmpty() && link?.kind == LinkKind.PLACE && !link.name.isNullOrEmpty()) {
                name = link.name!!
            }
            if (name.isEmpty() && rawUrl.isEmpty()) {
                skipped += 1
                continue
            }
            if (name.isEmpty()) {
                name = "Unnamed place"
                issues += "$baseName row ${offset + 2}: the link did not contain a place name, so it was saved as \"Unnamed place\" for review."
            }
            val linkIsAmbiguous = link?.kind == LinkKind.AMBIGUOUS
            if (linkIsAmbiguous) {
                issues += "$baseName row ${offset + 2}: \"$name\" has a link that does not identify one place; link details were left empty."
            }

            val entry = ImportedPlace(
                name = name,
                address = rawAddress,
                sourceURL = rawUrl,
                note = ImportedPlace.appendNote(rawNote, rawComment),
                tags = Place.splitTags(rawTags),
                categoryNames = listOf(listName),
                source = PlaceSource.TAKEOUT_CSV,
                needsReview = linkIsAmbiguous || (rawTitle.isEmpty() && link?.kind != LinkKind.PLACE)
            )
            if (link?.kind == LinkKind.PLACE) {
                if (entry.address.isEmpty() && !link.address.isNullOrEmpty()) entry.address = link.address!!
                link.coordinate?.let {
                    entry.latitude = it.latitude
                    entry.longitude = it.longitude
                }
                if (!link.placeId.isNullOrEmpty()) entry.placeId = link.placeId!!
                if (!link.featureId.isNullOrEmpty()) entry.featureId = link.featureId!!
                if (!link.featureKey.isNullOrEmpty()) entry.featureKey = link.featureKey!!
            }
            if (entry.name.trim().isEmpty()) {
                skipped += 1
                continue
            }
            places += entry
        }

        return FileParseResult(places, issues, dataRows.size, skipped)
    }

    private class CsvColumns(header: List<String>, dataRows: List<List<String>>) {
        val titleIndex: Int?
        val noteIndex: Int?
        val urlIndex: Int?
        val tagsIndex: Int?
        val commentIndex: Int?
        val addressIndex: Int?

        init {
            val folded = header.map { TextNormalizer.phrase(it) }
            fun first(names: List<String>): Int? {
                for (name in names) {
                    val index = folded.indexOf(TextNormalizer.phrase(name))
                    if (index >= 0) return index
                }
                return null
            }

            var url = first(listOf("url", "link", "uri", "web", "website", "bağlantı", "baglanti", "lien", "enlace", "リンク", "링크", "网址"))
            if (url == null) {
                val counts = IntArray(header.size)
                for (row in dataRows.take(5)) {
                    for (index in row.indices.take(counts.size)) {
                        val lower = row[index].trim().lowercase(Locale.ROOT)
                        if (lower.startsWith("http://") || lower.startsWith("https://") || lower.startsWith("www.") || lower.contains("maps.app.goo.gl")) {
                            counts[index] += 1
                        }
                    }
                }
                val bestIndex = counts.indices.maxByOrNull { counts[it] }
                if (bestIndex != null && counts[bestIndex] > 0) url = bestIndex
            }
            urlIndex = url

            val titleNamed = first(
                listOf(
                    "title", "name", "place", "place name", "başlık", "baslik", "ad", "isim",
                    "titre", "nom", "título", "titulo", "nombre", "nome", "タイトル", "名前", "제목", "이름"
                )
            )
            titleIndex = titleNamed ?: folded.indices.firstOrNull { it != url }

            val noteNamed = first(listOf("note", "notes", "not", "notlar", "notu", "nota", "notas", "mémo", "memo", "メモ", "노트", "notiz", "notizie"))
            noteIndex = noteNamed ?: titleIndex?.let { if (it + 1 < header.size && it + 1 != url) it + 1 else null }

            val addressNamed = first(
                listOf("address", "adres", "adresse", "anschrift", "indirizzo", "dirección", "direccion", "endereço", "endereco", "住所", "주소", "адрес")
            )
            addressIndex = addressNamed

            var tags = first(listOf("tags", "tag", "etiket", "etiketler", "étiquettes", "etiquettes", "etiquetas", "etiqueta", "タグ", "태그"))
            var comment = first(listOf("comment", "comments", "yorum", "yorumlar", "commentaire", "commentaires", "comentario", "comentarios", "commento", "kommentar", "コメント", "코멘트"))

            // Takeout historically writes Title,Note,URL,Tags,Comment without localized headers.
            if (tags == null && addressNamed == null && url == 2 && (header.size == 5 || header.size == 4)) {
                val candidate = 3
                if (candidate != url && candidate != titleIndex && candidate != noteIndex && candidate != addressNamed) {
                    tags = candidate
                }
            }
            if (comment == null && tags != null && addressNamed == null && url == 2 && header.size == 5) {
                val candidate = 4
                if (candidate != url && candidate != titleIndex && candidate != noteIndex && candidate != tags) {
                    comment = candidate
                }
            }
            tagsIndex = tags
            commentIndex = comment
        }
    }

    // MARK: JSON

    fun parseJson(text: String, baseName: String): FileParseResult {
        val root: Any? = try {
            JSONTokener(text).nextValue()
        } catch (_: Exception) {
            return FileParseResult(emptyList(), listOf("$baseName: the JSON file could not be parsed."), 0, 0)
        }
        if (root is JSONObject) {
            root.optJSONArray("features")?.let { return parseGeoJson(it, baseName) }
            root.optJSONArray("places")?.let { return parseGenericList(it, baseName) }
            root.optJSONArray("items")?.let { return parseGenericList(it, baseName) }
        }
        if (root is JSONArray) return parseGenericList(root, baseName)
        return FileParseResult(
            emptyList(),
            listOf("$baseName: unsupported JSON shape. Expected Takeout GeoJSON (features) or a list of places."),
            0,
            0
        )
    }

    private fun parseGeoJson(features: JSONArray, baseName: String): FileParseResult {
        val places = mutableListOf<ImportedPlace>()
        val issues = mutableListOf<String>()
        var skipped = 0

        for (index in 0 until features.length()) {
            val feature = features.optJSONObject(index)
            if (feature == null) {
                skipped += 1
                continue
            }
            val props = feature.optJSONObject("properties") ?: JSONObject()
            val location = props.optJSONObject("location") ?: JSONObject()

            var name = jsonString(location, "name", "Name")
                ?: jsonString(props, "name", "Name", "title", "Title", "place_name", "placeName")
                ?: ""
            var address = jsonString(location, "address", "Address") ?: jsonString(props, "address", "Address") ?: ""
            val city = jsonString(props, "city", "City", "locality") ?: jsonString(location, "city", "locality") ?: ""
            val urlString = jsonString(props, "google_maps_url", "googleMapsUrl", "Google Maps URL", "google_maps_URL", "url", "URL") ?: ""
            val note = jsonString(props, "note", "Note", "comment", "Comment") ?: ""
            val listNames = stringList(firstJsonValue(props, "lists", "categories"))
                ?: stringList(firstJsonValue(props, "list", "listName", "list_name", "category"))
            val categoryNames = if (!listNames.isNullOrEmpty()) listNames else listOf("Starred places")
            val tags = stringList(firstJsonValue(props, "tags", "Tags")) ?: emptyList()
            val geometry = feature.optJSONObject("geometry")
            var coordinate = geoJsonCoordinate(geometry?.opt("coordinates"))

            val link = if (urlString.isNotEmpty()) MapsLinkParser.parse(urlString) else null
            val linkIsAmbiguous = link?.kind == LinkKind.AMBIGUOUS
            val linkIsPlace = link?.kind == LinkKind.PLACE

            if (coordinate == null && linkIsPlace) coordinate = link?.coordinate
            if (name.isEmpty() && linkIsPlace && !link?.name.isNullOrEmpty()) name = link!!.name!!
            if (address.isEmpty() && linkIsPlace && !link?.address.isNullOrEmpty()) address = link!!.address!!

            var placeId = jsonString(props, "placeId", "place_id", "placeID") ?: ""
            var featureId = jsonString(props, "featureId", "feature_id", "ftid") ?: ""
            var featureKey = if (featureId.isEmpty()) "" else (MapsLinkParser.featureKeyFromFeatureId(featureId) ?: "")
            if (placeId.isEmpty() && linkIsPlace && !link?.placeId.isNullOrEmpty()) placeId = link!!.placeId!!
            if (featureId.isEmpty() && linkIsPlace && !link?.featureId.isNullOrEmpty()) featureId = link!!.featureId!!
            if (featureKey.isEmpty() && linkIsPlace && !link?.featureKey.isNullOrEmpty()) featureKey = link!!.featureKey!!

            if (name.isEmpty() && coordinate == null && placeId.isEmpty() && featureId.isEmpty() && featureKey.isEmpty()) {
                skipped += 1
                issues += "$baseName feature ${index + 1}: skipped because it has no name, coordinates, or IDs."
                continue
            }
            if (name.isEmpty()) {
                name = "Unnamed place"
                issues += "$baseName feature ${index + 1}: no place name was present, so it was saved for review."
            }
            if (linkIsAmbiguous) {
                issues += "$baseName feature ${index + 1}: \"$name\" has a link that does not identify one place; link details were left empty."
            }

            places += ImportedPlace(
                name = name,
                city = city,
                address = address,
                latitude = coordinate?.latitude,
                longitude = coordinate?.longitude,
                placeId = placeId,
                featureId = featureId,
                featureKey = featureKey,
                sourceURL = urlString,
                note = note,
                tags = tags,
                categoryNames = categoryNames,
                source = PlaceSource.TAKEOUT_JSON,
                needsReview = linkIsAmbiguous || name == "Unnamed place"
            )
        }
        return FileParseResult(places, issues, features.length(), skipped)
    }

    private fun parseGenericList(rawPlaces: JSONArray, baseName: String): FileParseResult {
        val places = mutableListOf<ImportedPlace>()
        val issues = mutableListOf<String>()
        var skipped = 0

        for (index in 0 until rawPlaces.length()) {
            val obj = rawPlaces.optJSONObject(index)
            if (obj == null) {
                skipped += 1
                continue
            }
            val location = obj.optJSONObject("location") ?: JSONObject()
            var name = jsonString(obj, "name", "title", "Title", "place", "placeName") ?: jsonString(location, "name") ?: ""
            val address = jsonString(obj, "address", "Address") ?: jsonString(location, "address") ?: ""
            val city = jsonString(obj, "city", "City", "locality", "town") ?: ""
            val urlString = jsonString(obj, "url", "URL", "link", "google_maps_url", "googleMapsUrl", "mapsUrl") ?: ""
            val note = jsonString(obj, "note", "Note", "notes", "comment", "Comment") ?: ""
            val categoryNames = stringList(firstJsonValue(obj, "lists", "categories", "list", "listName", "list_name", "category", "collection"))
                ?: listOf("Imported")
            val tags = stringList(firstJsonValue(obj, "tags", "Tags")) ?: emptyList()

            var coordinate: PlaceCoordinate? = null
            val lat = jsonDouble(obj.opt("lat") ?: obj.opt("latitude"))
            val lng = jsonDouble(obj.opt("lng") ?: obj.opt("lon") ?: obj.opt("longitude"))
            if (lat != null && lng != null && PlaceCoordinate.isValid(lat, lng)) {
                coordinate = PlaceCoordinate(lat, lng)
            }
            if (coordinate == null) {
                val geometry = obj.optJSONObject("geometry")
                coordinate = geoJsonCoordinate(geometry?.opt("coordinates") ?: obj.opt("coordinates"))
            }

            val link = if (urlString.isNotEmpty()) MapsLinkParser.parse(urlString) else null
            val linkIsAmbiguous = link?.kind == LinkKind.AMBIGUOUS
            val linkIsPlace = link?.kind == LinkKind.PLACE
            if (coordinate == null && linkIsPlace) coordinate = link?.coordinate
            if (name.isEmpty() && linkIsPlace && !link?.name.isNullOrEmpty()) name = link!!.name!!

            var placeId = jsonString(obj, "placeId", "place_id", "placeID") ?: ""
            var featureId = jsonString(obj, "featureId", "feature_id", "ftid") ?: ""
            var featureKey = if (featureId.isEmpty()) "" else (MapsLinkParser.featureKeyFromFeatureId(featureId) ?: "")
            if (placeId.isEmpty() && linkIsPlace && !link?.placeId.isNullOrEmpty()) placeId = link!!.placeId!!
            if (featureId.isEmpty() && linkIsPlace && !link?.featureId.isNullOrEmpty()) featureId = link!!.featureId!!
            if (featureKey.isEmpty() && linkIsPlace && !link?.featureKey.isNullOrEmpty()) featureKey = link!!.featureKey!!

            if (name.isEmpty() && coordinate == null && placeId.isEmpty() && featureId.isEmpty() && featureKey.isEmpty()) {
                skipped += 1
                issues += "$baseName item ${index + 1}: skipped because it has no name, coordinates, or IDs."
                continue
            }
            if (name.isEmpty()) {
                name = "Unnamed place"
                issues += "$baseName item ${index + 1}: no place name was present, so it was saved for review."
            }
            if (linkIsAmbiguous) {
                issues += "$baseName item ${index + 1}: \"$name\" has a link that does not identify one place; link details were left empty."
            }

            places += ImportedPlace(
                name = name,
                city = city,
                address = address,
                latitude = coordinate?.latitude,
                longitude = coordinate?.longitude,
                placeId = placeId,
                featureId = featureId,
                featureKey = featureKey,
                sourceURL = urlString,
                note = note,
                tags = tags,
                categoryNames = categoryNames,
                source = PlaceSource.TAKEOUT_JSON,
                needsReview = linkIsAmbiguous || name == "Unnamed place"
            )
        }
        return FileParseResult(places, issues, rawPlaces.length(), skipped)
    }

    private fun geoJsonCoordinate(value: Any?): PlaceCoordinate? {
        val array = value as? JSONArray ?: return null
        if (array.length() < 2) return null
        val lng = jsonDouble(array.opt(0)) ?: return null
        val lat = jsonDouble(array.opt(1)) ?: return null
        return if (PlaceCoordinate.isValid(lat, lng)) PlaceCoordinate(lat, lng) else null
    }

    private fun firstJsonValue(obj: JSONObject, vararg keys: String): Any? {
        for (key in keys) {
            if (!obj.has(key) || obj.isNull(key)) continue
            return obj.opt(key)
        }
        return null
    }

    private fun jsonString(obj: JSONObject, vararg keys: String): String? {
        for (key in keys) {
            if (!obj.has(key) || obj.isNull(key)) continue
            val value = obj.opt(key)
            val text = when (value) {
                is String -> value.trim()
                is Number -> value.toString()
                else -> null
            }
            if (!text.isNullOrEmpty()) return text
        }
        return null
    }

    private fun jsonDouble(value: Any?): Double? {
        val number = when (value) {
            is Number -> value.toDouble()
            is String -> value.trim().toDoubleOrNull()
            else -> null
        }
        return number?.takeIf { it.isFinite() }
    }

    private fun stringList(value: Any?): List<String>? {
        when (value) {
            null -> return null
            is JSONArray -> {
                val strings = (0 until value.length()).mapNotNull { index ->
                    when (val element = value.opt(index)) {
                        is String -> element.trim()
                        is Number -> element.toString()
                        else -> null
                    }
                }.filter { it.isNotEmpty() }
                return strings.ifEmpty { null }
            }
            is String -> {
                val trimmed = value.trim()
                if (trimmed.isEmpty()) return null
                // List names may contain commas, so semicolons and newlines are the safe separators here.
                val parts = trimmed.split(';', '\n').map { it.trim() }.filter { it.isNotEmpty() }
                return parts.ifEmpty { null }
            }
            else -> return null
        }
    }
}

/** RFC 4180-compatible CSV reader that keeps empty cells and supports embedded newlines and quotes. */
object CSV {
    fun parse(input: String): List<List<String>> {
        val text = input.removePrefix("\uFEFF")
        val rows = mutableListOf<List<String>>()
        var row = mutableListOf<String>()
        val field = StringBuilder()
        var inQuotes = false
        var index = 0

        fun endRow() {
            row.add(field.toString())
            field.setLength(0)
            rows.add(row)
            row = mutableListOf()
        }

        while (index < text.length) {
            val character = text[index]
            if (inQuotes) {
                if (character == '"') {
                    if (index + 1 < text.length && text[index + 1] == '"') {
                        field.append('"')
                        index += 2
                        continue
                    }
                    inQuotes = false
                } else {
                    field.append(character)
                }
            } else {
                when (character) {
                    '"' -> if (field.isEmpty()) inQuotes = true else field.append(character)
                    ',' -> {
                        row.add(field.toString())
                        field.setLength(0)
                    }
                    '\r' -> {
                        if (index + 1 < text.length && text[index + 1] == '\n') index += 1
                        endRow()
                    }
                    '\n' -> endRow()
                    else -> field.append(character)
                }
            }
            index += 1
        }
        if (field.isNotEmpty() || row.isNotEmpty() || inQuotes) endRow()
        return rows
    }
}
