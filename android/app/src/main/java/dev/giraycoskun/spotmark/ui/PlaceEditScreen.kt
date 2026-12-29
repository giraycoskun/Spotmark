package dev.giraycoskun.spotmark.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import dev.giraycoskun.spotmark.core.Category
import dev.giraycoskun.spotmark.core.Place
import dev.giraycoskun.spotmark.core.PlaceCoordinate
import dev.giraycoskun.spotmark.core.PlaceSource
import dev.giraycoskun.spotmark.core.SmartSuggestionPrompt
import dev.giraycoskun.spotmark.core.SmartSuggestions
import dev.giraycoskun.spotmark.core.StoreException
import java.util.Locale

private sealed interface CoordinateParse {
    data object Empty : CoordinateParse
    data class Ok(val coordinate: PlaceCoordinate) : CoordinateParse
    data object Invalid : CoordinateParse
}

private fun parseCoordinateNumber(raw: String): Double? {
    val text = raw.trim()
    if (text.isEmpty()) return null
    text.toDoubleOrNull()?.let { return it }
    if (!text.contains('.') && text.contains(',')) return text.replace(',', '.').toDoubleOrNull()
    return null
}

private fun parseCoordinatesFromFields(latRaw: String, lngRaw: String): CoordinateParse {
    val latText = latRaw.trim()
    val lngText = lngRaw.trim()
    if (latText.isEmpty() && lngText.isEmpty()) return CoordinateParse.Empty
    if (lngText.isEmpty()) {
        PlaceCoordinate.parseLatLng(latText)?.let { return CoordinateParse.Ok(it) }
    }
    val lat = parseCoordinateNumber(latText) ?: return CoordinateParse.Invalid
    val lng = parseCoordinateNumber(lngText) ?: return CoordinateParse.Invalid
    if (!PlaceCoordinate.isValid(lat, lng)) return CoordinateParse.Invalid
    return CoordinateParse.Ok(PlaceCoordinate(lat, lng))
}

@Composable
fun PlaceEditScreen(
    viewModel: SpotmarkViewModel,
    placeId: String?,
    onDone: () -> Unit,
    onCancel: () -> Unit
) {
    val context = LocalContext.current
    val original = remember(placeId) { placeId?.let { id -> viewModel.catalog.places.firstOrNull { it.id == id } } }
    val initialCoordinate = original?.coordinate
    val posix = Locale.US

    var name by remember(placeId) { mutableStateOf(original?.name ?: "") }
    var city by remember(placeId) { mutableStateOf(original?.city ?: "") }
    var address by remember(placeId) { mutableStateOf(original?.address ?: "") }
    var latitudeText by remember(placeId) {
        mutableStateOf(initialCoordinate?.let { String.format(posix, "%.6f", it.latitude) } ?: "")
    }
    var longitudeText by remember(placeId) {
        mutableStateOf(initialCoordinate?.let { String.format(posix, "%.6f", it.longitude) } ?: "")
    }
    var placeIdText by remember(placeId) { mutableStateOf(original?.placeId ?: "") }
    var note by remember(placeId) { mutableStateOf(original?.note ?: "") }
    var tagsText by remember(placeId) { mutableStateOf(original?.tags?.joinToString(", ") ?: "") }
    var selectedCategoryIds by remember(placeId) { mutableStateOf(original?.categoryIds ?: emptyList()) }
    var newListName by remember { mutableStateOf("") }
    var errorMessage by remember { mutableStateOf<String?>(null) }
    var isSuggesting by remember { mutableStateOf(false) }
    var suggestionMessage by remember { mutableStateOf<String?>(null) }
    var suggestionIsError by remember { mutableStateOf(false) }
    val aiConfig = remember { SmartSuggestions.configured(context) }
    val originalImportedNote = original?.importedNote ?: ""

    if (placeId != null && original == null) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(SpotTheme.Background)
                .systemBarsPadding()
                .padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center
        ) {
            Text("This place is no longer in the library.", style = MaterialTheme.typography.titleMedium, color = SpotTheme.Ink)
            TextButton(onClick = onCancel) { Text("Close", color = SpotTheme.Accent) }
        }
        return
    }

    fun toggleCategory(id: String) {
        selectedCategoryIds = if (id in selectedCategoryIds) selectedCategoryIds - id else selectedCategoryIds + id
    }

    fun addNewList() {
        val raw = newListName.trim()
        if (raw.isEmpty()) return
        val category = viewModel.categoryByName(raw) ?: viewModel.addCategory(raw)
        if (category != null && category.id !in selectedCategoryIds) {
            selectedCategoryIds = selectedCategoryIds + category.id
        }
        newListName = ""
        suggestionMessage = null
    }

    fun applySuggestions(suggestions: List<String>) {
        val added = mutableListOf<String>()
        var ids = selectedCategoryIds
        for (suggestion in suggestions) {
            val existing = viewModel.categoryByName(suggestion)
            val category: Category? = existing ?: viewModel.addCategory(suggestion)
            if (category != null) {
                if (category.id !in ids) {
                    ids = ids + category.id
                    added += category.name
                }
            }
        }
        selectedCategoryIds = ids
        suggestionIsError = false
        suggestionMessage = if (added.isEmpty()) {
            "Those lists are already selected."
        } else {
            "Added: ${added.joinToString(", ")}. Remove any chip above if you do not want it."
        }
    }

    fun suggestCategories() {
        val cleanName = name.trim()
        if (cleanName.isEmpty() || aiConfig == null) return
        isSuggesting = true
        suggestionMessage = null
        suggestionIsError = false
        val prompt = SmartSuggestionPrompt(
            name = cleanName,
            city = city.trim(),
            address = address.trim(),
            tags = Place.splitTags(tagsText),
            note = note.trim()
        )
        val existing = viewModel.catalog.categories.map { it.name }
        viewModel.suggestCategories(prompt, existing) { result ->
            isSuggesting = false
            result.onSuccess { applySuggestions(it) }
                .onFailure {
                    suggestionIsError = true
                    suggestionMessage = it.message ?: "Smart suggestions failed."
                }
        }
    }

    fun save() {
        errorMessage = null
        val cleanName = name.trim()
        if (cleanName.isEmpty()) {
            errorMessage = StoreException.EmptyName.message
            return
        }
        val coordinate: PlaceCoordinate? = when (val parsed = parseCoordinatesFromFields(latitudeText, longitudeText)) {
            CoordinateParse.Empty -> null
            is CoordinateParse.Ok -> parsed.coordinate
            CoordinateParse.Invalid -> {
                errorMessage = "Enter both latitude and longitude as decimal degrees, or leave both empty. Coordinates cannot be 0, 0."
                return
            }
        }
        val cleanTags = Place.splitTags(tagsText)
        if (original == null) {
            val place = Place(
                name = cleanName,
                city = city.trim(),
                address = address.trim(),
                latitude = coordinate?.latitude,
                longitude = coordinate?.longitude,
                placeId = placeIdText.trim(),
                note = note.trim(),
                tags = cleanTags,
                categoryIds = selectedCategoryIds,
                source = PlaceSource.MANUAL,
                needsReview = false
            )
            viewModel.addManualPlace(place)
                .onSuccess { onDone() }
                .onFailure { errorMessage = it.message ?: "Could not save this place." }
        } else {
            val updated = original.copy(
                name = cleanName,
                city = city.trim(),
                address = address.trim(),
                latitude = coordinate?.latitude,
                longitude = coordinate?.longitude,
                placeId = placeIdText.trim(),
                note = note,
                tags = cleanTags,
                categoryIds = selectedCategoryIds
            )
            viewModel.updatePlace(updated)
                .onSuccess { onDone() }
                .onFailure { errorMessage = it.message ?: "Could not save this place." }
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(SpotTheme.Background)
            .systemBarsPadding()
            .imePadding()
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 8.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            TextButton(onClick = onCancel) {
                Text("Cancel", style = MaterialTheme.typography.labelLarge, color = SpotTheme.SecondaryInk)
            }
            Text(
                text = if (original == null) "Add a place" else "Edit place",
                style = MaterialTheme.typography.titleMedium,
                color = SpotTheme.Ink,
                modifier = Modifier.weight(1f)
            )
            Spacer(Modifier.width(48.dp))
        }

        Column(
            modifier = Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(top = 10.dp, bottom = 20.dp),
            verticalArrangement = Arrangement.spacedBy(22.dp)
        ) {
            if (original?.needsReview == true) {
                MissingDetailsBanner(
                    text = "This place came from an ambiguous or incomplete link. Check the name and fill in any missing details before saving.",
                    review = true
                )
            }

            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SectionLabel("Place")
                SpotField(
                    value = name,
                    onValueChange = { name = it },
                    placeholder = "e.g. Time Out Market Lisboa",
                    label = "Name (required)",
                    semanticLabel = "Name"
                )
                SpotField(
                    value = city,
                    onValueChange = { city = it },
                    placeholder = "e.g. Lisboa",
                    label = "City",
                    semanticLabel = "City",
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words)
                )
                SpotField(
                    value = address,
                    onValueChange = { address = it },
                    placeholder = "Street and postal address",
                    label = "Address",
                    semanticLabel = "Address",
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words)
                )
            }

            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SectionLabel("Coordinates & Place ID")
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    SpotField(
                        value = latitudeText,
                        onValueChange = { latitudeText = it },
                        placeholder = "38.7069",
                        label = "Latitude",
                        semanticLabel = "Latitude",
                        modifier = Modifier.weight(1f),
                        keyboardOptions = KeyboardOptions(
                            keyboardType = KeyboardType.Text,
                            capitalization = KeyboardCapitalization.None,
                            autoCorrectEnabled = false
                        )
                    )
                    SpotField(
                        value = longitudeText,
                        onValueChange = { longitudeText = it },
                        placeholder = "-9.1458",
                        label = "Longitude",
                        semanticLabel = "Longitude",
                        modifier = Modifier.weight(1f),
                        keyboardOptions = KeyboardOptions(
                            keyboardType = KeyboardType.Text,
                            capitalization = KeyboardCapitalization.None,
                            autoCorrectEnabled = false
                        )
                    )
                }
                SpotField(
                    value = placeIdText,
                    onValueChange = { placeIdText = it },
                    placeholder = "ChIJ… (optional)",
                    label = "Place ID",
                    semanticLabel = "Place ID",
                    keyboardOptions = KeyboardOptions(
                        keyboardType = KeyboardType.Text,
                        capitalization = KeyboardCapitalization.None,
                        autoCorrectEnabled = false
                    )
                )
                Text(
                    "Decimal degrees. Leave both empty if you do not know them, or paste “latitude, longitude” into Latitude. A Maps feature ID is not the same as a Place ID.",
                    style = MaterialTheme.typography.bodySmall,
                    color = SpotTheme.SecondaryInk
                )
            }

            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SectionLabel("Lists")
                if (viewModel.catalog.categories.isEmpty()) {
                    Text("No lists yet. Create your first one below.", style = MaterialTheme.typography.bodySmall, color = SpotTheme.SecondaryInk)
                } else {
                    FlowRowCompat {
                        viewModel.catalog.categories.forEach { category ->
                            CategoryPill(
                                category = category,
                                selected = category.id in selectedCategoryIds,
                                modifier = Modifier.clickable { toggleCategory(category.id) }
                            )
                        }
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    SpotField(
                        value = newListName,
                        onValueChange = { newListName = it },
                        placeholder = "New list name",
                        modifier = Modifier.weight(1f),
                        semanticLabel = "New list name",
                        keyboardOptions = KeyboardOptions(autoCorrectEnabled = false)
                    )
                    Box(
                        modifier = Modifier
                            .size(46.dp)
                            .clip(RoundedCornerShape(14.dp))
                            .background(if (newListName.trim().isEmpty()) SpotTheme.Accent.copy(alpha = 0.4f) else SpotTheme.Accent)
                            .clickable(enabled = newListName.trim().isNotEmpty()) { addNewList() },
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Rounded.Add, contentDescription = "Create list", tint = Color.White)
                    }
                }
                Text(
                    "A place can belong to more than one list. Each list gets a color automatically, editable in Settings.",
                    style = MaterialTheme.typography.bodySmall,
                    color = SpotTheme.SecondaryInk
                )
            }

            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionLabel("Smart categories (optional)")
                if (aiConfig != null) {
                    SpotPrimaryButton(
                        text = if (isSuggesting) "Thinking…" else "Suggest lists with AI",
                        onClick = { suggestCategories() },
                        icon = Icons.Rounded.AutoAwesome,
                        enabled = !isSuggesting && name.trim().isNotEmpty(),
                        containerColor = SpotTheme.Teal
                    )
                    Text(
                        "Uses ${aiConfig.model} at ${android.net.Uri.parse(aiConfig.baseUrl).host ?: aiConfig.baseUrl}. Suggestions are added to the list chips above so you can remove any before saving.",
                        style = MaterialTheme.typography.bodySmall,
                        color = SpotTheme.SecondaryInk
                    )
                    suggestionMessage?.let { message ->
                        Text(
                            text = message,
                            style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold),
                            color = if (suggestionIsError) SpotTheme.Danger else SpotTheme.Teal
                        )
                    }
                } else {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(SpotTheme.TealSoft.copy(alpha = 0.55f))
                            .padding(12.dp),
                        horizontalArrangement = Arrangement.spacedBy(9.dp)
                    ) {
                        Icon(Icons.Rounded.AutoAwesome, contentDescription = null, tint = SpotTheme.Teal, modifier = Modifier.size(18.dp))
                        Text(
                            "Optional. Add an OpenAI-compatible provider in Settings → Smart categories to suggest lists for a place. Spotmark works fully without it.",
                            style = MaterialTheme.typography.bodySmall,
                            color = SpotTheme.SecondaryInk
                        )
                    }
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SectionLabel("Tags & note")
                SpotField(
                    value = tagsText,
                    onValueChange = { tagsText = it },
                    placeholder = "coffee, sunset, weekend",
                    label = "Tags",
                    semanticLabel = "Tags",
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false)
                )
                SpotField(
                    value = note,
                    onValueChange = { note = it },
                    placeholder = "Why did you save it?",
                    label = "Personal note",
                    semanticLabel = "Personal note",
                    singleLine = false,
                    minLines = 3,
                    maxLines = 8
                )
                if (originalImportedNote.isNotEmpty() && originalImportedNote != note) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(SpotTheme.SurfaceMuted.copy(alpha = 0.7f))
                            .padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        Text("Original Takeout note", style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Bold), color = SpotTheme.SecondaryInk)
                        Text(originalImportedNote, style = MaterialTheme.typography.bodySmall, color = SpotTheme.SecondaryInk)
                    }
                }
            }

            if (original != null) {
                Text(
                    "Source: ${original.source.label}${if (original.sourceURL.isEmpty()) "" else " · link kept for reference"}",
                    style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal),
                    color = SpotTheme.TertiaryInk
                )
            }
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .background(SpotTheme.Background)
                .padding(horizontal = 20.dp)
                .padding(top = 10.dp, bottom = 10.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            HorizontalDivider(color = SpotTheme.Hairline, modifier = Modifier.padding(bottom = 2.dp))
            errorMessage?.let { message ->
                Text(
                    text = message,
                    style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold),
                    color = SpotTheme.Danger
                )
            }
            SpotPrimaryButton(
                text = if (original == null) "Add place" else "Save changes",
                onClick = { save() },
                icon = Icons.Rounded.Check
            )
        }
    }
}
