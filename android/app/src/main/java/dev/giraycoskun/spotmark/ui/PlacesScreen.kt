package dev.giraycoskun.spotmark.ui

import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Directions
import androidx.compose.material.icons.rounded.FileDownload
import androidx.compose.material.icons.rounded.LocationOn
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.giraycoskun.spotmark.core.Catalog
import dev.giraycoskun.spotmark.core.Category
import dev.giraycoskun.spotmark.core.FuzzySearch
import dev.giraycoskun.spotmark.core.Place
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
fun PlacesScreen(
    viewModel: SpotmarkViewModel,
    initialSearch: String?,
    onOpenPlace: (String) -> Unit,
    onAddPlace: () -> Unit,
    onOpenImport: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val catalog = viewModel.catalog
    var search by rememberSaveable { mutableStateOf(initialSearch ?: "") }
    var selectedCategoryId by rememberSaveable { mutableStateOf<String?>(null) }

    val usedCategories = remember(catalog) {
        catalog.categories.filter { category -> catalog.places.any { category.id in it.categoryIds } }
    }
    val usedCategoryIds = usedCategories.map { it.id }
    LaunchedEffect(usedCategoryIds) {
        if (selectedCategoryId != null && selectedCategoryId !in usedCategoryIds) selectedCategoryId = null
    }
    val activeCategoryId = selectedCategoryId?.takeIf { it in usedCategoryIds }

    val displayed = remember(catalog, search, activeCategoryId) {
        val base = if (activeCategoryId != null) catalog.places.filter { activeCategoryId in it.categoryIds } else catalog.places
        val query = search.trim()
        if (query.isEmpty()) {
            base.sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.name })
        } else {
            FuzzySearch.rank(base, catalog.categories, query)
        }
    }

    fun loadSampleLibrary() {
        scope.launch {
            val batch = withContext(Dispatchers.IO) { viewModel.sampleBatch(false) }
            if (batch.places.isEmpty()) {
                Toast.makeText(context, "The synthetic sample files are missing from this build.", Toast.LENGTH_SHORT).show()
            } else {
                viewModel.importBatch(batch)
            }
        }
    }

    LazyColumn(
        modifier = Modifier
            .fillMaxSize()
            .background(SpotTheme.Background),
        contentPadding = PaddingValues(bottom = 28.dp)
    ) {
        item {
            PlacesHeader(
                catalog = catalog,
                onAdd = onAddPlace,
                onImport = onOpenImport
            )
        }
        if (catalog.places.isEmpty()) {
            item {
                EmptyLibraryCard(
                    modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp),
                    onImport = onOpenImport,
                    onLoadSamples = { loadSampleLibrary() },
                    onAdd = onAddPlace
                )
            }
        } else {
            val isFiltering = search.trim().isNotEmpty() || activeCategoryId != null
            item {
                Column {
                    SpotSearchField(
                        value = search,
                        onValueChange = { search = it },
                        modifier = Modifier.padding(horizontal = 20.dp)
                    )
                    if (usedCategories.isNotEmpty()) {
                        Spacer(Modifier.height(12.dp))
                        HorizontalChipsRow {
                            FilterChip(
                                title = "All ${catalog.places.size}",
                                selected = activeCategoryId == null,
                                onClick = { selectedCategoryId = null }
                            )
                            usedCategories.forEach { category ->
                                CategoryPill(
                                    category = category,
                                    selected = activeCategoryId == category.id,
                                    modifier = Modifier.clickable {
                                        selectedCategoryId = if (activeCategoryId == category.id) null else category.id
                                    }
                                )
                            }
                        }
                    }
                    Spacer(Modifier.height(4.dp))
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 20.dp)
                            .padding(top = 14.dp, bottom = 10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = if (isFiltering) "${displayed.size} ${if (displayed.size == 1) "result" else "results"}" else "All places",
                            style = MaterialTheme.typography.titleSmall,
                            color = SpotTheme.Ink
                        )
                        if (isFiltering && search.trim().isNotEmpty()) {
                            Spacer(Modifier.width(8.dp))
                            Text("fuzzy search", style = MaterialTheme.typography.bodySmall, color = SpotTheme.TertiaryInk)
                        }
                        Spacer(Modifier.weight(1f))
                        if (isFiltering) {
                            Text(
                                text = "Clear",
                                style = MaterialTheme.typography.labelLarge,
                                color = SpotTheme.Accent,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(8.dp))
                                    .clickable {
                                        search = ""
                                        selectedCategoryId = null
                                    }
                                    .padding(horizontal = 6.dp, vertical = 4.dp)
                                    .semantics { contentDescription = "Clear search and filters" }
                            )
                        }
                    }
                }
            }
            if (displayed.isEmpty()) {
                item {
                    EmptyFilterCard(
                        modifier = Modifier.padding(horizontal = 20.dp, vertical = 6.dp),
                        onClear = {
                            search = ""
                            selectedCategoryId = null
                        }
                    )
                }
            } else {
                items(displayed, key = { it.id }) { place ->
                    PlaceCard(
                        place = place,
                        categories = catalog.categoriesFor(place),
                        onOpen = { onOpenPlace(place.id) },
                        onNavigate = { MapsLauncher.openNavigation(context, place) },
                        modifier = Modifier
                            .padding(horizontal = 20.dp)
                            .padding(bottom = 12.dp)
                    )
                }
            }
        }
    }
}

@Composable
private fun PlacesHeader(catalog: Catalog, onAdd: () -> Unit, onImport: () -> Unit) {
    val count = catalog.places.size
    val cities = catalog.places.map { it.city.trim() }.filter { it.isNotEmpty() }.toSet().size
    val subtitle = when {
        count == 0 -> "Local-first places from Google Maps"
        cities > 0 -> "$count ${if (count == 1) "place" else "places"} · $cities ${if (cities == 1) "city" else "cities"}"
        else -> "$count ${if (count == 1) "place" else "places"}"
    }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = 20.dp, end = 20.dp, top = 10.dp, bottom = 18.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .size(44.dp)
                .clip(RoundedCornerShape(14.dp))
                .background(SpotTheme.Ink),
            contentAlignment = Alignment.Center
        ) {
            Icon(Icons.Rounded.LocationOn, contentDescription = null, tint = SpotTheme.AccentSoft, modifier = Modifier.size(24.dp))
        }
        Spacer(Modifier.width(12.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text("Spotmark", style = MaterialTheme.typography.displaySmall, color = SpotTheme.Ink)
            Text(subtitle, style = MaterialTheme.typography.bodySmall, color = SpotTheme.SecondaryInk)
        }
        CircleIconButton(
            icon = Icons.Rounded.FileDownload,
            contentDescription = "Open import",
            onClick = onImport
        )
        Spacer(Modifier.width(8.dp))
        CircleIconButton(
            icon = Icons.Rounded.Add,
            contentDescription = "Add a place",
            onClick = onAdd,
            background = SpotTheme.Accent,
            tint = Color.White,
            border = false
        )
    }
}

@Composable
private fun EmptyLibraryCard(
    modifier: Modifier = Modifier,
    onImport: () -> Unit,
    onLoadSamples: () -> Unit,
    onAdd: () -> Unit
) {
    SpotmarkCard(modifier = modifier.fillMaxWidth(), cornerRadius = 24.dp) {
        Column(modifier = Modifier.padding(22.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Box(
                modifier = Modifier
                    .size(72.dp)
                    .clip(RoundedCornerShape(22.dp))
                    .background(SpotTheme.AccentSoft),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Rounded.LocationOn, contentDescription = null, tint = SpotTheme.Accent, modifier = Modifier.size(38.dp))
            }
            Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
                Text(
                    "Your Google Maps places, finally searchable.",
                    style = MaterialTheme.typography.headlineMedium,
                    color = SpotTheme.Ink
                )
                Text(
                    "Save a place straight from Google Maps with the share sheet, or bring your Google Takeout lists in bulk. Tags, notes, lists and search stay on this device.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = SpotTheme.SecondaryInk
                )
            }
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                TipRow("Share a Google Maps place → choose Spotmark.")
                TipRow("Import Saved list CSVs or Saved Places.json from Takeout.")
                TipRow("Search by name, city, list, tag or note, even with typos.")
            }
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SpotPrimaryButton(
                    text = "Import Google Takeout",
                    onClick = onImport,
                    icon = Icons.Rounded.FileDownload
                )
                SpotSecondaryButton(
                    text = "Load sample library",
                    onClick = onLoadSamples,
                    modifier = Modifier.fillMaxWidth(),
                    icon = Icons.Rounded.AutoAwesome
                )
                TextButton(onClick = onAdd, modifier = Modifier.fillMaxWidth()) {
                    Text("Add a place manually", style = MaterialTheme.typography.labelLarge, color = SpotTheme.Accent)
                }
            }
        }
    }
}

@Composable
private fun TipRow(text: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(9.dp), verticalAlignment = Alignment.Top) {
        Box(
            modifier = Modifier
                .padding(top = 6.dp)
                .size(5.dp)
                .clip(RoundedCornerShape(50))
                .background(SpotTheme.Teal)
        )
        Text(text, style = MaterialTheme.typography.bodySmall, color = SpotTheme.SecondaryInk)
    }
}

@Composable
private fun EmptyFilterCard(modifier: Modifier = Modifier, onClear: () -> Unit) {
    SpotmarkCard(modifier = modifier.fillMaxWidth(), cornerRadius = 18.dp) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 22.dp, vertical = 26.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Icon(Icons.Rounded.LocationOn, contentDescription = null, tint = SpotTheme.TertiaryInk, modifier = Modifier.size(28.dp))
            Text("No places match", style = MaterialTheme.typography.titleLarge, color = SpotTheme.Ink)
            Text(
                "Try a shorter word, a city, a tag or a note. Fuzzy search tolerates small typos.",
                style = MaterialTheme.typography.bodySmall,
                color = SpotTheme.SecondaryInk
            )
            TextButton(onClick = onClear) {
                Text("Clear search and filters", style = MaterialTheme.typography.labelLarge, color = SpotTheme.Accent)
            }
        }
    }
}

@Composable
fun PlaceCard(
    place: Place,
    categories: List<Category>,
    onOpen: () -> Unit,
    onNavigate: () -> Unit,
    modifier: Modifier = Modifier
) {
    SpotmarkCard(modifier = modifier.fillMaxWidth(), cornerRadius = 18.dp) {
        Row(modifier = Modifier.height(IntrinsicSize.Min)) {
            Box(
                modifier = Modifier
                    .padding(start = 12.dp, top = 16.dp, bottom = 16.dp)
                    .width(4.dp)
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(3.dp))
                    .background(categoryAccent(categories))
            )
            Column(
                modifier = Modifier
                    .weight(1f)
                    .clickable { onOpen() }
                    .semantics { contentDescription = "Open ${place.name}" }
                    .padding(horizontal = 12.dp, vertical = 14.dp),
                verticalArrangement = Arrangement.spacedBy(7.dp)
            ) {
                Text(
                    text = place.name,
                    style = MaterialTheme.typography.titleLarge,
                    color = SpotTheme.Ink,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
                if (place.needsReview) NeedsReviewPill()
                if (place.displayLocation.isNotBlank()) {
                    Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.Top) {
                        Icon(
                            Icons.Rounded.LocationOn,
                            contentDescription = null,
                            tint = SpotTheme.SecondaryInk,
                            modifier = Modifier
                                .padding(top = 2.dp)
                                .size(12.dp)
                        )
                        Text(
                            text = place.displayLocation,
                            style = MaterialTheme.typography.bodySmall,
                            color = SpotTheme.SecondaryInk,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
                if (categories.isNotEmpty() || place.tags.isNotEmpty()) {
                    FlowRowCompat(horizontalSpacing = 6.dp, verticalSpacing = 6.dp) {
                        categories.take(2).forEach { CategoryPill(category = it) }
                        place.tags.take(3).forEach { TagChip(name = it) }
                        if (place.tags.size > 3) {
                            Text(
                                text = "+${place.tags.size - 3}",
                                style = MaterialTheme.typography.labelMedium,
                                color = SpotTheme.TertiaryInk,
                                modifier = Modifier.padding(vertical = 6.dp)
                            )
                        }
                    }
                }
                val preview = notePreview(place.note)
                if (preview.isNotEmpty()) {
                    Text(
                        text = preview,
                        style = MaterialTheme.typography.bodySmall.copy(fontStyle = FontStyle.Italic),
                        color = SpotTheme.SecondaryInk,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
            Box(
                modifier = Modifier
                    .padding(end = 12.dp)
                    .align(Alignment.CenterVertically)
            ) {
                CircleIconButton(
                    icon = Icons.Rounded.Directions,
                    contentDescription = "Navigate to ${place.name} in Google Maps",
                    onClick = onNavigate,
                    background = SpotTheme.AccentSoft,
                    tint = SpotTheme.Accent,
                    border = false,
                    size = 42.dp,
                    iconSize = 21.dp
                )
            }
        }
    }
}
