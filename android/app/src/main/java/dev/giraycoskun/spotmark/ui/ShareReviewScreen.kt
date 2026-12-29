package dev.giraycoskun.spotmark.ui

import android.widget.Toast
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
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bookmark
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.LocationOn
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import dev.giraycoskun.spotmark.core.Catalog
import dev.giraycoskun.spotmark.core.LinkKind
import dev.giraycoskun.spotmark.core.ParsedPlaceLink
import dev.giraycoskun.spotmark.core.Place
import dev.giraycoskun.spotmark.core.ShareSaveOutcome
import dev.giraycoskun.spotmark.core.TextNormalizer

@Composable
fun ShareReviewScreen(viewModel: SpotmarkViewModel, state: ShareState) {
    when (state) {
        ShareState.None -> Unit
        is ShareState.Resolving -> ShareResolvingLayout(onCancel = viewModel::dismissShare)
        is ShareState.Ready -> ShareReviewForm(viewModel, state)
    }
}

@Composable
private fun ShareHeader(onCancel: () -> Unit) {
    Column {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 20.dp, end = 8.dp, top = 16.dp, bottom = 12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(
                modifier = Modifier
                    .size(40.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(SpotTheme.AccentSoft),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Rounded.LocationOn, contentDescription = null, tint = SpotTheme.Accent, modifier = Modifier.size(23.dp))
            }
            Spacer(Modifier.width(12.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text("Save to Spotmark", style = MaterialTheme.typography.titleLarge, color = SpotTheme.Ink)
                Text("A local-first companion for Google Maps", style = MaterialTheme.typography.bodySmall, color = SpotTheme.SecondaryInk)
            }
            TextButton(onClick = onCancel) {
                Text("Cancel", style = MaterialTheme.typography.labelLarge, color = SpotTheme.SecondaryInk)
            }
        }
        HorizontalDivider(color = SpotTheme.Hairline)
    }
}

@Composable
private fun ShareResolvingLayout(onCancel: () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(SpotTheme.Background)
            .systemBarsPadding()
    ) {
        ShareHeader(onCancel = onCancel)
        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .padding(30.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center
        ) {
            CircularProgressIndicator(color = SpotTheme.Accent)
            Spacer(Modifier.size(14.dp))
            Text("Resolving this Google Maps link…", style = MaterialTheme.typography.titleSmall, color = SpotTheme.SecondaryInk)
            Text(
                "Public short links are expanded once to read the place.",
                style = MaterialTheme.typography.bodySmall,
                color = SpotTheme.TertiaryInk
            )
        }
    }
}

private fun existingShareMatch(catalog: Catalog, resolution: ParsedPlaceLink): Place? {
    if (resolution.kind != LinkKind.PLACE) return null
    val placeId = resolution.placeId
    if (!placeId.isNullOrEmpty()) {
        catalog.places.firstOrNull { it.placeId == placeId }?.let { return it }
    }
    val featureKey = resolution.featureKey
    if (!featureKey.isNullOrEmpty()) {
        catalog.places.firstOrNull { it.featureKey == featureKey }?.let { return it }
    }
    val coordinate = resolution.coordinate
    val name = resolution.name
    if (coordinate != null && !name.isNullOrBlank()) {
        val key = TextNormalizer.phrase(name)
        return catalog.places.firstOrNull { place ->
            TextNormalizer.phrase(place.name) == key &&
                place.coordinate?.let { it.distanceMeters(coordinate) <= 30 } == true
        }
    }
    return null
}

@Composable
private fun ShareReviewForm(viewModel: SpotmarkViewModel, state: ShareState.Ready) {
    val context = LocalContext.current
    val resolution = state.resolution
    val existing = remember(state.id) { existingShareMatch(viewModel.catalog, resolution) }

    var name by remember(state.id) { mutableStateOf(resolution.name ?: "") }
    var city by remember(state.id) {
        mutableStateOf(existing?.city?.takeIf { it.isNotBlank() } ?: resolution.city ?: "")
    }
    var address by remember(state.id) { mutableStateOf(resolution.address ?: "") }
    var note by remember(state.id) {
        mutableStateOf(if (existing != null && existing.note == existing.importedNote) "" else existing?.note ?: "")
    }
    var tagsText by remember(state.id) { mutableStateOf("") }
    var selectedCategoryIds by remember(state.id) { mutableStateOf(existing?.categoryIds ?: emptyList()) }
    var errorMessage by remember { mutableStateOf<String?>(null) }
    var showOptional by remember { mutableStateOf(false) }

    val isSinglePlace = resolution.kind == LinkKind.PLACE
    val needsReview = resolution.kind != LinkKind.PLACE || resolution.name == null
    val warning = when {
        resolution.kind != LinkKind.PLACE -> resolution.message
        resolution.name == null -> resolution.message ?: "Google Maps did not include a place name in this link. Add one before saving."
        else -> null
    }
    val sourceURL = if (resolution.kind == LinkKind.NOT_MAPS) "" else resolution.sourceURL ?: ""
    val placeIdValue = if (isSinglePlace) resolution.placeId ?: "" else ""
    val featureIdValue = if (isSinglePlace) resolution.featureId ?: "" else ""
    val featureKeyValue = if (isSinglePlace) resolution.featureKey ?: "" else ""
    val coordinate = if (isSinglePlace) resolution.coordinate else null

    val detailPills = remember(state.id) {
        val pills = mutableListOf<String>()
        if (isSinglePlace) {
            if (coordinate != null) pills += "Coordinates"
            if (!resolution.placeId.isNullOrEmpty()) pills += "Place ID"
            else if (!resolution.featureId.isNullOrEmpty()) pills += "Maps reference"
            if (resolution.name != null) pills += "Name"
        } else if (sourceURL.isNotEmpty()) {
            pills += "Link kept for reference"
        }
        pills
    }

    fun toggleCategory(id: String) {
        selectedCategoryIds = if (id in selectedCategoryIds) selectedCategoryIds - id else selectedCategoryIds + id
    }

    fun save() {
        errorMessage = null
        val cleanName = name.trim()
        if (cleanName.isEmpty()) {
            errorMessage = "Add a place name before saving."
            return
        }
        val draft = ShareDraft(
            name = cleanName,
            city = city.trim(),
            address = address.trim(),
            note = note.trim(),
            tags = Place.splitTags(tagsText),
            categoryIds = selectedCategoryIds,
            latitude = coordinate?.latitude,
            longitude = coordinate?.longitude,
            placeId = placeIdValue,
            featureId = featureIdValue,
            featureKey = featureKeyValue,
            sourceURL = sourceURL,
            needsReview = needsReview
        )
        viewModel.saveShare(draft).onSuccess { outcome ->
            val message = if (outcome == ShareSaveOutcome.ADDED) "Saved to Spotmark" else "Updated in Spotmark"
            Toast.makeText(context, message, Toast.LENGTH_SHORT).show()
        }.onFailure {
            errorMessage = it.message ?: "Could not save this place."
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(SpotTheme.Background)
            .systemBarsPadding()
            .imePadding()
    ) {
        ShareHeader(onCancel = viewModel::dismissShare)
        Column(
            modifier = Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(top = 16.dp, bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            if (!warning.isNullOrEmpty()) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(14.dp))
                        .background(SpotTheme.WarningBackground)
                        .padding(12.dp),
                    horizontalArrangement = Arrangement.spacedBy(9.dp),
                    verticalAlignment = Alignment.Top
                ) {
                    Text("!", style = MaterialTheme.typography.titleSmall, color = SpotTheme.Warning)
                    Text(
                        warning,
                        style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.Medium),
                        color = SpotTheme.Warning,
                        modifier = Modifier.weight(1f)
                    )
                }
            }

            if (detailPills.isNotEmpty()) {
                FlowRowCompat(horizontalSpacing = 7.dp, verticalSpacing = 7.dp) {
                    detailPills.forEach { pill ->
                        Row(
                            modifier = Modifier
                                .clip(RoundedCornerShape(50))
                                .background(SpotTheme.TealSoft)
                                .padding(horizontal = 10.dp, vertical = 6.dp),
                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text("✓", style = MaterialTheme.typography.labelSmall, color = SpotTheme.Teal)
                            Text(pill, style = MaterialTheme.typography.labelMedium, color = SpotTheme.Teal)
                        }
                    }
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                SectionLabel("Place")
                SpotField(
                    value = name,
                    onValueChange = { name = it },
                    placeholder = "Place name (required)",
                    semanticLabel = "Place name",
                    textStyle = MaterialTheme.typography.titleLarge
                )
                if (name.trim().isEmpty()) {
                    Text(
                        "A name is required. Spotmark will not guess a place from an ambiguous link.",
                        style = MaterialTheme.typography.bodySmall,
                        color = SpotTheme.SecondaryInk
                    )
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                SectionLabel("Lists")
                if (viewModel.catalog.categories.isEmpty()) {
                    Text("No lists yet. You can create one in Spotmark.", style = MaterialTheme.typography.bodySmall, color = SpotTheme.SecondaryInk)
                } else {
                    FlowRowCompat(horizontalSpacing = 8.dp, verticalSpacing = 8.dp) {
                        viewModel.catalog.categories.forEach { category ->
                            CategoryPill(
                                category = category,
                                selected = category.id in selectedCategoryIds,
                                modifier = Modifier.clickable { toggleCategory(category.id) }
                            )
                        }
                    }
                }
            }

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(SpotTheme.Surface)
                    .border(1.dp, SpotTheme.Hairline, RoundedCornerShape(14.dp))
                    .padding(horizontal = 14.dp, vertical = 10.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { showOptional = !showOptional }
                        .padding(vertical = 2.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        "Add city, tags or a note",
                        style = MaterialTheme.typography.labelLarge,
                        color = SpotTheme.Ink,
                        modifier = Modifier.weight(1f)
                    )
                    Icon(
                        if (showOptional) Icons.Rounded.KeyboardArrowUp else Icons.Rounded.KeyboardArrowDown,
                        contentDescription = if (showOptional) "Hide optional fields" else "Show optional fields",
                        tint = SpotTheme.SecondaryInk
                    )
                }
                if (showOptional) {
                    SpotField(
                        value = city,
                        onValueChange = { city = it },
                        placeholder = "City",
                        semanticLabel = "City",
                        keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(
                            capitalization = androidx.compose.ui.text.input.KeyboardCapitalization.Words
                        )
                    )
                    SpotField(
                        value = tagsText,
                        onValueChange = { tagsText = it },
                        placeholder = "Tags, separated by commas",
                        semanticLabel = "Tags",
                        keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(
                            capitalization = androidx.compose.ui.text.input.KeyboardCapitalization.None,
                            autoCorrectEnabled = false
                        )
                    )
                    SpotField(
                        value = note,
                        onValueChange = { note = it },
                        placeholder = "Personal note",
                        semanticLabel = "Personal note",
                        singleLine = false,
                        minLines = 2,
                        maxLines = 4
                    )
                }
            }

            errorMessage?.let { message ->
                Text(message, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = SpotTheme.Danger)
            }
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .background(SpotTheme.Background)
                .padding(horizontal = 20.dp)
                .padding(top = 10.dp, bottom = 10.dp),
            verticalArrangement = Arrangement.spacedBy(7.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            HorizontalDivider(color = SpotTheme.Hairline)
            SpotPrimaryButton(
                text = "Save place",
                onClick = { save() },
                icon = Icons.Rounded.Bookmark,
                enabled = name.trim().isNotEmpty()
            )
            Text(
                "Saves locally on this device. Nothing is uploaded.",
                style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal),
                color = SpotTheme.TertiaryInk
            )
        }
    }
}
