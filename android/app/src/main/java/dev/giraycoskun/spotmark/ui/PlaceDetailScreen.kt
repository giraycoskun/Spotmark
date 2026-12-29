package dev.giraycoskun.spotmark.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.net.Uri
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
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
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Directions
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.LocationOn
import androidx.compose.material.icons.rounded.Map
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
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
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.giraycoskun.spotmark.core.Place
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
fun PlaceDetailScreen(
    placeId: String,
    viewModel: SpotmarkViewModel,
    onBack: () -> Unit,
    onEdit: () -> Unit,
    onDeleted: () -> Unit
) {
    val context = LocalContext.current
    val place = viewModel.catalog.places.firstOrNull { it.id == placeId }
    var showDeleteConfirm by remember { mutableStateOf(false) }

    if (place == null) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(SpotTheme.Background)
                .systemBarsPadding()
                .padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center
        ) {
            Icon(Icons.Rounded.LocationOn, contentDescription = null, tint = SpotTheme.TertiaryInk, modifier = Modifier.size(34.dp))
            Spacer(Modifier.height(10.dp))
            Text("This place was removed", style = MaterialTheme.typography.titleLarge, color = SpotTheme.Ink)
            TextButton(onClick = onBack) { Text("Go back", color = SpotTheme.Accent) }
        }
        return
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(SpotTheme.Background)
            .systemBarsPadding()
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 8.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onBack) {
                Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "Back", tint = SpotTheme.Ink)
            }
            Text("Place", style = MaterialTheme.typography.titleMedium, color = SpotTheme.Ink)
            Spacer(Modifier.weight(1f))
            TextButton(onClick = onEdit) {
                Icon(Icons.Rounded.Edit, contentDescription = null, tint = SpotTheme.Accent, modifier = Modifier.size(16.dp))
                Spacer(Modifier.width(5.dp))
                Text("Edit", style = MaterialTheme.typography.labelLarge, color = SpotTheme.Accent)
            }
        }

        Column(
            modifier = Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(top = 6.dp, bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            DetailHeroCard(place, viewModel)
            if (place.needsReview) {
                MissingDetailsBanner(
                    text = "This link did not identify one place, so Spotmark saved only the details you confirmed. Check the name and fill in anything missing.",
                    review = true
                )
            } else if (place.missingMetadataLabels.isNotEmpty()) {
                MissingDetailsBanner(
                    text = "Not set: ${place.missingMetadataLabels.joinToString(", ")}. Tap Edit details to add them."
                )
            }

            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SpotPrimaryButton(
                    text = "Navigate in Google Maps",
                    onClick = { MapsLauncher.openNavigation(context, place) },
                    icon = Icons.Rounded.Directions
                )
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    SpotSecondaryButton(
                        text = "Open place",
                        onClick = { MapsLauncher.openPlace(context, place) },
                        modifier = Modifier.weight(1f),
                        icon = Icons.Rounded.Map
                    )
                    SpotSecondaryButton(
                        text = "Edit details",
                        onClick = onEdit,
                        modifier = Modifier.weight(1f),
                        icon = Icons.Rounded.Edit
                    )
                }
                Text(
                    "Opens Google Maps with driving directions when it is installed; otherwise the link opens in your browser.",
                    style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal),
                    color = SpotTheme.TertiaryInk
                )
            }

            DetailNoteCard(place)
            DetailInfoCard(place, context)

            TextButton(
                onClick = { showDeleteConfirm = true },
                modifier = Modifier.fillMaxWidth()
            ) {
                Icon(Icons.Rounded.Delete, contentDescription = null, tint = SpotTheme.Danger, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(7.dp))
                Text("Delete place", style = MaterialTheme.typography.labelLarge, color = SpotTheme.Danger)
            }
        }
    }

    if (showDeleteConfirm) {
        AlertDialog(
            onDismissRequest = { showDeleteConfirm = false },
            containerColor = SpotTheme.Surface,
            title = { Text("Delete this place?", style = MaterialTheme.typography.titleLarge, color = SpotTheme.Ink) },
            text = {
                Text(
                    "This removes it from Spotmark on this device. Google Maps is not changed.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = SpotTheme.SecondaryInk
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    showDeleteConfirm = false
                    viewModel.deletePlace(place.id)
                    onDeleted()
                }) { Text("Delete ${place.name}", color = SpotTheme.Danger) }
            },
            dismissButton = {
                TextButton(onClick = { showDeleteConfirm = false }) { Text("Cancel", color = SpotTheme.SecondaryInk) }
            }
        )
    }
}

@Composable
private fun DetailHeroCard(place: Place, viewModel: SpotmarkViewModel) {
    val categories = viewModel.catalog.categoriesFor(place)
    val accent = categoryAccent(categories)
    SpotmarkCard(modifier = Modifier.fillMaxWidth(), cornerRadius = 24.dp) {
        Column {
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(6.dp)
                    .background(accent)
            )
            Column(modifier = Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(11.dp)) {
                if (categories.isNotEmpty()) {
                    FlowRowCompat { categories.forEach { CategoryPill(category = it) } }
                }
                Text(place.name, style = MaterialTheme.typography.headlineMedium, color = SpotTheme.Ink)
                if (place.displayLocation.isNotBlank()) {
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.Top) {
                        Icon(
                            Icons.Rounded.LocationOn,
                            contentDescription = null,
                            tint = SpotTheme.SecondaryInk,
                            modifier = Modifier
                                .padding(top = 2.dp)
                                .size(16.dp)
                        )
                        Text(place.displayLocation, style = MaterialTheme.typography.bodyMedium, color = SpotTheme.SecondaryInk)
                    }
                }
                if (place.tags.isNotEmpty()) {
                    FlowRowCompat { place.tags.forEach { TagChip(name = it) } }
                } else if (categories.isEmpty() && place.displayLocation.isBlank()) {
                    Text(
                        "Add a city, list or tags to make this place easier to find.",
                        style = MaterialTheme.typography.bodySmall,
                        color = SpotTheme.SecondaryInk
                    )
                }
            }
        }
    }
}

@Composable
private fun DetailNoteCard(place: Place) {
    SpotmarkCard(modifier = Modifier.fillMaxWidth(), cornerRadius = 18.dp) {
        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(9.dp)) {
            SectionLabel("Personal note")
            if (place.note.isBlank()) {
                Text("No note yet. Add one from Edit details.", style = MaterialTheme.typography.bodyMedium, color = SpotTheme.SecondaryInk)
            } else {
                Text(place.note, style = MaterialTheme.typography.bodyLarge, color = SpotTheme.Ink)
                if (place.noteWasEdited) {
                    HorizontalDivider(color = SpotTheme.Hairline)
                    Text("Original Takeout note", style = MaterialTheme.typography.labelMedium, color = SpotTheme.SecondaryInk)
                    Text(
                        place.importedNote,
                        style = MaterialTheme.typography.bodySmall.copy(fontStyle = FontStyle.Italic),
                        color = SpotTheme.SecondaryInk
                    )
                }
            }
        }
    }
}

@Composable
private fun DetailInfoCard(place: Place, context: Context) {
    SpotmarkCard(modifier = Modifier.fillMaxWidth(), cornerRadius = 18.dp) {
        Column(modifier = Modifier.padding(16.dp)) {
            SectionLabel("Details", modifier = Modifier.padding(bottom = 10.dp))
            InfoRow("City", place.city, "Not set")
            RowDivider()
            InfoRow("Address", place.address, "Not set")
            RowDivider()
            InfoRow("Coordinates", coordinateText(place), "Not set", monospace = place.hasCoordinates)
            RowDivider()
            PlaceIdRow(place, context)
            if (place.featureId.isNotBlank()) {
                RowDivider()
                InfoRow("Maps reference", place.featureId, "Not set", monospace = true)
            }
            RowDivider()
            SourceLinkRow(place, context)
            RowDivider()
            InfoRow("Source", place.source.label, "")
            RowDivider()
            InfoRow("Added", formatDate(place.createdAt), "")
        }
    }
}

@Composable
private fun RowDivider() {
    HorizontalDivider(
        color = SpotTheme.Hairline,
        modifier = Modifier.padding(vertical = 10.dp)
    )
}

@Composable
private fun InfoRow(label: String, value: String, emptyText: String, monospace: Boolean = false) {
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.Top) {
        Text(label, style = MaterialTheme.typography.labelMedium, color = SpotTheme.SecondaryInk, modifier = Modifier.width(98.dp))
        if (value.isBlank()) {
            Text(emptyText, style = MaterialTheme.typography.bodyMedium, color = SpotTheme.TertiaryInk, modifier = Modifier.weight(1f))
        } else {
            Text(
                value,
                style = if (monospace) MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace) else MaterialTheme.typography.bodyMedium,
                color = SpotTheme.Ink,
                modifier = Modifier.weight(1f)
            )
        }
    }
}

@Composable
private fun PlaceIdRow(place: Place, context: Context) {
    var copied by remember { mutableStateOf(false) }
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.Top) {
        Text("Place ID", style = MaterialTheme.typography.labelMedium, color = SpotTheme.SecondaryInk, modifier = Modifier.width(98.dp))
        if (place.placeId.isBlank()) {
            Text("Not set", style = MaterialTheme.typography.bodyMedium, color = SpotTheme.TertiaryInk, modifier = Modifier.weight(1f))
        } else {
            Text(
                place.placeId,
                style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
                color = SpotTheme.Ink,
                modifier = Modifier.weight(1f)
            )
            Icon(
                Icons.Rounded.ContentCopy,
                contentDescription = if (copied) "Place ID copied" else "Copy Place ID",
                tint = if (copied) SpotTheme.Teal else SpotTheme.Accent,
                modifier = Modifier
                    .size(18.dp)
                    .clickable {
                        val manager = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                        manager.setPrimaryClip(ClipData.newPlainText("Place ID", place.placeId))
                        copied = true
                        Toast.makeText(context, "Place ID copied", Toast.LENGTH_SHORT).show()
                    }
            )
        }
    }
}

@Composable
private fun SourceLinkRow(place: Place, context: Context) {
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.Top) {
        Text("Source link", style = MaterialTheme.typography.labelMedium, color = SpotTheme.SecondaryInk, modifier = Modifier.width(98.dp))
        if (place.sourceURL.isBlank() || Uri.parse(place.sourceURL).host == null) {
            Text("Not set", style = MaterialTheme.typography.bodyMedium, color = SpotTheme.TertiaryInk, modifier = Modifier.weight(1f))
        } else {
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(
                    Uri.parse(place.sourceURL).host?.removePrefix("www.") ?: place.sourceURL,
                    style = MaterialTheme.typography.bodyMedium,
                    color = SpotTheme.Ink,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    "Open link",
                    style = MaterialTheme.typography.labelMedium,
                    color = SpotTheme.Accent,
                    modifier = Modifier
                        .clip(RoundedCornerShape(6.dp))
                        .clickable { MapsLauncher.openUniversal(context, place.sourceURL) }
                        .padding(vertical = 2.dp)
                )
            }
        }
    }
}

private fun coordinateText(place: Place): String {
    val coordinate = place.coordinate ?: return ""
    return String.format(Locale.US, "%.6f, %.6f", coordinate.latitude, coordinate.longitude)
}

private fun formatDate(epochMillis: Long): String =
    SimpleDateFormat("MMM d, yyyy", Locale.getDefault()).format(Date(epochMillis))
