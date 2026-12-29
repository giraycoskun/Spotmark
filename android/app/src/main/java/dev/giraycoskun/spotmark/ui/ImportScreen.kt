package dev.giraycoskun.spotmark.ui

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.FolderOpen
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import dev.giraycoskun.spotmark.core.ImportBatch
import dev.giraycoskun.spotmark.core.ImportFile
import dev.giraycoskun.spotmark.core.ImportSummary
import dev.giraycoskun.spotmark.core.TakeoutImporter
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private data class PickedFiles(val files: List<ImportFile>, val unreadable: Int)

private fun readImportFiles(context: Context, uris: List<Uri>): PickedFiles {
    val files = mutableListOf<ImportFile>()
    var unreadable = 0
    for (uri in uris) {
        val name = displayName(context, uri) ?: "import-${files.size + 1}"
        val bytes = try {
            context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
        } catch (_: Exception) {
            null
        }
        if (bytes != null) files += ImportFile(name, bytes) else unreadable += 1
    }
    return PickedFiles(files, unreadable)
}

private fun displayName(context: Context, uri: Uri): String? {
    return try {
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) cursor.getString(0) else null
        } ?: uri.lastPathSegment
    } catch (_: Exception) {
        uri.lastPathSegment
    }
}

@Composable
fun ImportScreen(
    viewModel: SpotmarkViewModel,
    lastImport: Pair<ImportSummary, String>?,
    onPreview: (ImportBatch) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var isReading by remember { mutableStateOf(false) }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNullOrEmpty()) return@rememberLauncherForActivityResult
        scope.launch {
            isReading = true
            val picked = withContext(Dispatchers.IO) { readImportFiles(context, uris) }
            if (picked.files.isEmpty()) {
                isReading = false
                Toast.makeText(context, "Spotmark could not read the selected file(s).", Toast.LENGTH_LONG).show()
                return@launch
            }
            val batch = withContext(Dispatchers.IO) { TakeoutImporter.buildBatch(picked.files) }
            isReading = false
            if (batch.places.isEmpty()) {
                Toast.makeText(
                    context,
                    batch.issues.firstOrNull() ?: "No places were found in the selected files. Choose a Takeout Saved CSV or Saved Places.json.",
                    Toast.LENGTH_LONG
                ).show()
                return@launch
            }
            if (picked.unreadable > 0) {
                onPreview(batch.copy(issues = batch.issues + "Could not read ${picked.unreadable} selected file(s)."))
            } else {
                onPreview(batch)
            }
        }
    }

    fun previewSamples() {
        if (isReading) return
        scope.launch {
            isReading = true
            val batch = withContext(Dispatchers.IO) { viewModel.sampleBatch(false) }
            isReading = false
            if (batch.places.isEmpty()) {
                Toast.makeText(context, "The synthetic sample files are missing from this build.", Toast.LENGTH_LONG).show()
            } else {
                onPreview(batch)
            }
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(SpotTheme.Background)
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 20.dp)
            .padding(top = 10.dp, bottom = 32.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp)
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text("Import", style = MaterialTheme.typography.displaySmall, color = SpotTheme.Ink)
            Text(
                "Bring your Google Takeout lists into Spotmark.",
                style = MaterialTheme.typography.bodyMedium,
                color = SpotTheme.SecondaryInk
            )
        }

        if (lastImport != null) {
            val (summary, label) = lastImport
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(16.dp))
                    .background(SpotTheme.TealSoft.copy(alpha = 0.75f))
                    .padding(14.dp),
                horizontalArrangement = Arrangement.spacedBy(11.dp)
            ) {
                Icon(Icons.Rounded.CheckCircle, contentDescription = null, tint = SpotTheme.Teal, modifier = Modifier.size(22.dp))
                Column(verticalArrangement = Arrangement.spacedBy(3.dp), modifier = Modifier.weight(1f)) {
                    Text("Last import complete", style = MaterialTheme.typography.titleSmall, color = SpotTheme.Ink)
                    Text(
                        "Added ${summary.added} ${if (summary.added == 1) "place" else "places"} · Updated ${summary.merged} existing ${if (summary.merged == 1) "place" else "places"}",
                        style = MaterialTheme.typography.bodySmall,
                        color = SpotTheme.SecondaryInk
                    )
                    if (label.isNotBlank()) {
                        Text(label, style = MaterialTheme.typography.labelSmall.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.Normal), color = SpotTheme.SecondaryInk, maxLines = 2)
                    }
                }
            }
        }

        SpotmarkCard(modifier = Modifier.fillMaxWidth()) {
            Column(modifier = Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(13.dp)) {
                SectionLabel("How it works")
                ImportStep("1", "Export from Google Takeout", "At takeout.google.com choose Saved for one CSV per list, and/or Maps (your places) for Saved Places.json.")
                ImportStep("2", "Unzip, then choose files", "Keep the CSV and JSON files together or pick a single list. List names come from CSV filenames; notes, tags and comments are kept.")
                ImportStep("3", "Review before importing", "Spotmark previews what it found, merges duplicates by Place ID, Maps reference or URL, and keeps rows with missing details for you to edit.")
            }
        }

        SpotmarkCard(modifier = Modifier.fillMaxWidth()) {
            Column(modifier = Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SpotPrimaryButton(
                    text = if (isReading) "Reading files…" else "Choose Takeout files",
                    onClick = { picker.launch(arrayOf("text/*", "application/json", "application/octet-stream")) },
                    icon = Icons.Rounded.FolderOpen,
                    enabled = !isReading
                )
                Text(
                    "Accepts Saved list CSVs (Title, Note, URL, Tags, Comment, including localized headers) and Saved Places.json GeoJSON. You can select several files at once.",
                    style = MaterialTheme.typography.bodySmall,
                    color = SpotTheme.SecondaryInk
                )
                HorizontalDivider(color = SpotTheme.Hairline)
                SpotSecondaryButton(
                    text = "Preview synthetic sample library",
                    onClick = { previewSamples() },
                    modifier = Modifier.fillMaxWidth(),
                    icon = Icons.Rounded.AutoAwesome,
                    enabled = !isReading
                )
                Text(
                    "Uses the bundled synthetic fixtures: 12 rows across two lists and one GeoJSON export become 8 unique places, with duplicates merged.",
                    style = MaterialTheme.typography.bodySmall,
                    color = SpotTheme.SecondaryInk
                )
            }
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(SpotTheme.TealSoft.copy(alpha = 0.5f))
                .padding(14.dp),
            horizontalArrangement = Arrangement.spacedBy(9.dp)
        ) {
            Box(
                modifier = Modifier
                    .padding(top = 6.dp)
                    .size(5.dp)
                    .clip(CircleShape)
                    .background(SpotTheme.Teal)
            )
            Column(verticalArrangement = Arrangement.spacedBy(3.dp), modifier = Modifier.weight(1f)) {
                Text("Local-first and honest about limits", style = MaterialTheme.typography.titleSmall, color = SpotTheme.Ink)
                Text(
                    "Imported files are read on this device and never uploaded. Spotmark does not sign in to Google, scrape private lists, or sync changes back to Google Saved Lists. Re-import a fresh Takeout file to bring in newer additions.",
                    style = MaterialTheme.typography.bodySmall,
                    color = SpotTheme.SecondaryInk
                )
            }
        }
    }
}

@Composable
private fun ImportStep(number: String, title: String, detail: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top) {
        Box(
            modifier = Modifier
                .size(26.dp)
                .clip(CircleShape)
                .background(SpotTheme.AccentSoft),
            contentAlignment = Alignment.Center
        ) {
            Text(number, style = MaterialTheme.typography.labelMedium, color = SpotTheme.Accent)
        }
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(title, style = MaterialTheme.typography.titleSmall, color = SpotTheme.Ink)
            Text(detail, style = MaterialTheme.typography.bodySmall, color = SpotTheme.SecondaryInk)
        }
    }
}
