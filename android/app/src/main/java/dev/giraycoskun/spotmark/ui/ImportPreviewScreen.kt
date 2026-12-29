package dev.giraycoskun.spotmark.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.FileDownload
import androidx.compose.material.icons.rounded.LocationOn
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import dev.giraycoskun.spotmark.core.CategoryPalette
import dev.giraycoskun.spotmark.core.ImportBatch
import dev.giraycoskun.spotmark.core.ImportSummary
import dev.giraycoskun.spotmark.core.ImportedPlace
import dev.giraycoskun.spotmark.core.TextNormalizer
import java.util.Locale

@Composable
fun ImportPreviewScreen(
    viewModel: SpotmarkViewModel,
    batch: ImportBatch,
    onCancel: () -> Unit,
    onImported: (ImportSummary) -> Unit
) {
    val impact = viewModel.impact(batch)
    val previewPlaces = batch.places.take(50)

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(SpotTheme.Background)
            .systemBarsPadding()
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
                "Review import",
                style = MaterialTheme.typography.titleMedium,
                color = SpotTheme.Ink,
                modifier = Modifier.weight(1f)
            )
            Spacer(Modifier.width(56.dp))
        }

        Column(
            modifier = Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(top = 10.dp, bottom = 20.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            SummaryCard(batch, impact)
            if (batch.categoryNames.isNotEmpty()) {
                ListsInImportCard(batch, viewModel)
            }
            if (batch.issues.isNotEmpty()) {
                IssuesCard(batch)
            }
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    SectionLabel("What will be imported")
                    Spacer(Modifier.weight(1f))
                    Text("${batch.places.size} total", style = MaterialTheme.typography.bodySmall, color = SpotTheme.TertiaryInk)
                }
                previewPlaces.forEach { place -> PreviewPlaceRow(place, viewModel) }
                if (batch.places.size > previewPlaces.size) {
                    Text(
                        "and ${batch.places.size - previewPlaces.size} more places; all ${batch.places.size} will be imported.",
                        style = MaterialTheme.typography.bodySmall,
                        color = SpotTheme.SecondaryInk,
                        modifier = Modifier.fillMaxWidth().padding(top = 2.dp)
                    )
                }
            }
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .background(SpotTheme.Background)
                .padding(horizontal = 20.dp)
                .padding(top = 10.dp, bottom = 10.dp)
        ) {
            HorizontalDivider(color = SpotTheme.Hairline, modifier = Modifier.padding(bottom = 10.dp))
            SpotPrimaryButton(
                text = "Import ${batch.places.size} ${if (batch.places.size == 1) "place" else "places"}",
                onClick = { onImported(viewModel.importBatch(batch)) },
                icon = Icons.Rounded.FileDownload
            )
        }
    }
}

@Composable
private fun SummaryCard(batch: ImportBatch, impact: ImportSummary) {
    SpotmarkCard(modifier = Modifier.fillMaxWidth(), cornerRadius = 20.dp) {
        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(
                    modifier = Modifier
                        .size(44.dp)
                        .clip(RoundedCornerShape(13.dp))
                        .background(SpotTheme.TealSoft),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Rounded.FileDownload, contentDescription = null, tint = SpotTheme.Teal, modifier = Modifier.size(22.dp))
                }
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(
                        "${batch.places.size} ${if (batch.places.size == 1) "place" else "places"} ready",
                        style = MaterialTheme.typography.titleLarge,
                        color = SpotTheme.Ink
                    )
                    Text(
                        "${batch.rawRows} rows from ${batch.fileNames.size} ${if (batch.fileNames.size == 1) "file" else "files"}",
                        style = MaterialTheme.typography.bodySmall,
                        color = SpotTheme.SecondaryInk
                    )
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                StatBox("${impact.added}", "new", Modifier.weight(1f))
                StatBox("${impact.merged}", "will update", Modifier.weight(1f))
                StatBox("${batch.mergedInBatch}", "merged in files", Modifier.weight(1f))
            }
            Text(
                if (impact.added == 0 && impact.merged > 0) {
                    "Every place in this batch already exists. Importing will add any new lists, tags, notes or missing details without creating duplicates."
                } else {
                    "Duplicates are matched by Place ID, Maps reference, URL, or name with nearby coordinates. Missing details stay editable after import."
                },
                style = MaterialTheme.typography.bodySmall,
                color = SpotTheme.SecondaryInk
            )
            if (batch.fileNames.isNotEmpty()) {
                Text(
                    batch.fileNames.joinToString(" · "),
                    style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal),
                    color = SpotTheme.TertiaryInk,
                    maxLines = 3
                )
            }
        }
    }
}

@Composable
private fun StatBox(value: String, label: String, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(SpotTheme.SurfaceMuted.copy(alpha = 0.7f))
            .padding(vertical = 9.dp, horizontal = 4.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(1.dp)
    ) {
        Text(value, style = MaterialTheme.typography.titleMedium, color = SpotTheme.Ink)
        Text(label, style = MaterialTheme.typography.labelSmall, color = SpotTheme.SecondaryInk, maxLines = 1)
    }
}

@Composable
private fun ListsInImportCard(batch: ImportBatch, viewModel: SpotmarkViewModel) {
    SpotmarkCard(modifier = Modifier.fillMaxWidth(), cornerRadius = 18.dp) {
        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            SectionLabel("Lists in this import")
            FlowRowCompat(horizontalSpacing = 8.dp, verticalSpacing = 8.dp) {
                batch.categoryNames.forEach { name ->
                    val count = batch.places.count { place ->
                        place.categoryNames.any { TextNormalizer.fold(it) == TextNormalizer.fold(name) }
                    }
                    val colorHex = viewModel.categoryByName(name)?.colorHex ?: CategoryPalette.colorHex(name)
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                        CategoryPill(name = name, colorHex = colorHex)
                        Text("$count", style = MaterialTheme.typography.labelMedium, color = SpotTheme.SecondaryInk)
                    }
                }
            }
            Text(
                "CSV list names come from filenames. Saved Places.json becomes “Starred places” unless the file names a list.",
                style = MaterialTheme.typography.bodySmall,
                color = SpotTheme.SecondaryInk
            )
        }
    }
}

@Composable
private fun IssuesCard(batch: ImportBatch) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(SpotTheme.WarningBackground.copy(alpha = 0.78f))
            .padding(15.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Text(
            "${batch.issues.size} ${if (batch.issues.size == 1) "thing" else "things"} to check",
            style = MaterialTheme.typography.titleSmall,
            color = SpotTheme.Ink
        )
        batch.issues.take(6).forEach { issue ->
            Row(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.Top) {
                Text("•", style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.Bold), color = SpotTheme.Warning)
                Text(issue, style = MaterialTheme.typography.bodySmall, color = SpotTheme.Warning, modifier = Modifier.weight(1f))
            }
        }
        if (batch.issues.size > 6) {
            Text("and ${batch.issues.size - 6} more notes", style = MaterialTheme.typography.labelSmall, color = SpotTheme.Warning)
        }
        Text(
            "Ambiguous links are never guessed: the row is kept with the data that was actually present, marked Needs review in your library.",
            style = MaterialTheme.typography.bodySmall,
            color = SpotTheme.SecondaryInk
        )
    }
}

@Composable
private fun PreviewPlaceRow(place: ImportedPlace, viewModel: SpotmarkViewModel) {
    SpotmarkCard(modifier = Modifier.fillMaxWidth(), cornerRadius = 16.dp) {
        Column(modifier = Modifier.padding(13.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    place.name,
                    style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Bold),
                    color = SpotTheme.Ink,
                    modifier = Modifier.weight(1f)
                )
                if (place.needsReview) NeedsReviewPill()
            }
            val location = listOf(place.city, place.address).filter { it.isNotBlank() }.joinToString(" · ")
            Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.Top) {
                Icon(
                    Icons.Rounded.LocationOn,
                    contentDescription = null,
                    tint = SpotTheme.SecondaryInk,
                    modifier = Modifier
                        .padding(top = 2.dp)
                        .size(12.dp)
                )
                val coordinate = place.coordinate
                val coordinateLabel = if (coordinate != null) String.format(Locale.US, "%.4f, %.4f", coordinate.latitude, coordinate.longitude) else ""
                val text = when {
                    location.isNotEmpty() && coordinateLabel.isNotEmpty() -> "$location · $coordinateLabel"
                    location.isNotEmpty() -> location
                    coordinateLabel.isNotEmpty() -> coordinateLabel
                    else -> "No city, address or coordinates"
                }
                Text(text, style = MaterialTheme.typography.bodySmall, color = SpotTheme.SecondaryInk, modifier = Modifier.weight(1f))
            }
            if (place.categoryNames.isNotEmpty() || place.tags.isNotEmpty()) {
                FlowRowCompat(horizontalSpacing = 6.dp, verticalSpacing = 6.dp) {
                    place.categoryNames.forEach { name ->
                        val colorHex = viewModel.categoryByName(name)?.colorHex ?: CategoryPalette.colorHex(name)
                        CategoryPill(name = name, colorHex = colorHex)
                    }
                    place.tags.take(4).forEach { TagChip(name = it) }
                }
            }
            if (place.note.isNotBlank()) {
                Text(
                    notePreview(place.note),
                    style = MaterialTheme.typography.bodySmall.copy(fontStyle = FontStyle.Italic),
                    color = SpotTheme.SecondaryInk,
                    maxLines = 2
                )
            }
        }
    }
}
