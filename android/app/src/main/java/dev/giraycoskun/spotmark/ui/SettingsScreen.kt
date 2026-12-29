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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.LocationOn
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import dev.giraycoskun.spotmark.core.CategoryPalette
import dev.giraycoskun.spotmark.core.SmartSuggestions
import dev.giraycoskun.spotmark.core.TextNormalizer

@Composable
fun SettingsScreen(
    viewModel: SpotmarkViewModel,
    onEditCategory: (String) -> Unit
) {
    val prefs = viewModel.prefs
    var aiEnabled by remember { mutableStateOf(prefs.getBoolean(SmartSuggestions.ENABLED_KEY, false)) }
    var endpoint by remember {
        mutableStateOf(prefs.getString(SmartSuggestions.ENDPOINT_KEY, SmartSuggestions.DEFAULT_ENDPOINT) ?: SmartSuggestions.DEFAULT_ENDPOINT)
    }
    var model by remember {
        mutableStateOf(prefs.getString(SmartSuggestions.MODEL_KEY, SmartSuggestions.DEFAULT_MODEL) ?: SmartSuggestions.DEFAULT_MODEL)
    }
    var apiKey by remember { mutableStateOf(prefs.getString(SmartSuggestions.API_KEY_KEY, "") ?: "") }
    var newListName by remember { mutableStateOf("") }
    var showResetConfirm by remember { mutableStateOf(false) }
    val catalog = viewModel.catalog

    fun savePrefs() {
        prefs.edit()
            .putBoolean(SmartSuggestions.ENABLED_KEY, aiEnabled)
            .putString(SmartSuggestions.ENDPOINT_KEY, endpoint.trim())
            .putString(SmartSuggestions.MODEL_KEY, model.trim())
            .putString(SmartSuggestions.API_KEY_KEY, apiKey.trim())
            .apply()
    }

    fun addList() {
        val name = newListName.trim()
        if (name.isEmpty()) return
        val existing = viewModel.categoryByName(name)
        if (existing != null) {
            onEditCategory(existing.id)
        } else {
            viewModel.addCategory(name)
        }
        newListName = ""
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(SpotTheme.Background)
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 20.dp)
            .padding(top = 10.dp, bottom = 34.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp)
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text("Settings", style = MaterialTheme.typography.displaySmall, color = SpotTheme.Ink)
            Text(
                "Local-first controls, optional AI, and your lists.",
                style = MaterialTheme.typography.bodyMedium,
                color = SpotTheme.SecondaryInk
            )
        }

        SpotmarkCard(modifier = Modifier.fillMaxWidth()) {
            Column(modifier = Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(13.dp)) {
                SectionLabel("Smart categories (optional)")
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top) {
                    Icon(Icons.Rounded.AutoAwesome, contentDescription = null, tint = SpotTheme.Teal, modifier = Modifier.size(22.dp))
                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text("Suggest lists with AI", style = MaterialTheme.typography.titleSmall, color = SpotTheme.Ink)
                        Text(
                            "Adds a “Suggest lists with AI” button in Edit place. Off by default; every core feature works without it.",
                            style = MaterialTheme.typography.bodySmall,
                            color = SpotTheme.SecondaryInk
                        )
                    }
                    Switch(
                        checked = aiEnabled,
                        onCheckedChange = {
                            aiEnabled = it
                            savePrefs()
                        },
                        modifier = Modifier.semantics { contentDescription = "Enable smart suggestions" },
                        colors = SwitchDefaults.colors(
                            checkedThumbColor = Color.White,
                            checkedTrackColor = SpotTheme.Accent,
                            uncheckedThumbColor = Color.White,
                            uncheckedTrackColor = SpotTheme.Hairline,
                            uncheckedBorderColor = SpotTheme.Hairline
                        )
                    )
                }

                if (aiEnabled) {
                    Column(verticalArrangement = Arrangement.spacedBy(11.dp)) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(14.dp))
                                .background(SpotTheme.SurfaceMuted.copy(alpha = 0.65f))
                                .padding(horizontal = 13.dp, vertical = 11.dp)
                        ) {
                            Text(
                                "OpenAI-compatible · POST /chat/completions",
                                style = MaterialTheme.typography.bodySmall,
                                color = SpotTheme.SecondaryInk
                            )
                        }
                        SpotField(
                            value = endpoint,
                            onValueChange = { endpoint = it; savePrefs() },
                            placeholder = "https://api.openai.com/v1",
                            label = "Base URL",
                            semanticLabel = "Provider base URL",
                            keyboardOptions = KeyboardOptions(
                                keyboardType = KeyboardType.Uri,
                                capitalization = KeyboardCapitalization.None,
                                autoCorrectEnabled = false
                            )
                        )
                        SpotField(
                            value = model,
                            onValueChange = { model = it; savePrefs() },
                            placeholder = "gpt-4o-mini",
                            label = "Model",
                            semanticLabel = "Provider model",
                            keyboardOptions = KeyboardOptions(
                                keyboardType = KeyboardType.Text,
                                capitalization = KeyboardCapitalization.None,
                                autoCorrectEnabled = false
                            )
                        )
                        SpotField(
                            value = apiKey,
                            onValueChange = { apiKey = it; savePrefs() },
                            placeholder = "Required for OpenAI; optional for local servers",
                            label = "API key",
                            semanticLabel = "Provider API key",
                            keyboardOptions = KeyboardOptions(
                                keyboardType = KeyboardType.Password,
                                capitalization = KeyboardCapitalization.None,
                                autoCorrectEnabled = false
                            ),
                            visualTransformation = PasswordVisualTransformation()
                        )
                        Text(
                            "Stored in Spotmark's private app preferences on this device and sent only to the endpoint above when you tap Suggest. The default OpenAI model needs a paid OpenAI API key; any compatible endpoint works, including a local server where the key can be empty. Smart suggestions were not exercised with a live paid key in this MVP build.",
                            style = MaterialTheme.typography.bodySmall,
                            color = SpotTheme.SecondaryInk
                        )
                    }
                } else {
                    Text(
                        "To use OpenAI, add a paid API key, base URL https://api.openai.com/v1 and a model such as gpt-4o-mini. For a local server on this machine, use http://10.0.2.2:11434/v1 (Ollama) in the emulator with an empty key. Without this setup the Suggest button stays hidden and nothing is sent anywhere.",
                        style = MaterialTheme.typography.bodySmall,
                        color = SpotTheme.SecondaryInk
                    )
                }
            }
        }

        SpotmarkCard(modifier = Modifier.fillMaxWidth()) {
            Column(modifier = Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SectionLabel("Lists & colors")
                Text(
                    "Tap a list to rename it or change its color. Deleting a list removes it from places but keeps the places themselves.",
                    style = MaterialTheme.typography.bodySmall,
                    color = SpotTheme.SecondaryInk
                )
                if (catalog.categories.isEmpty()) {
                    Text("No lists yet. Create one below.", style = MaterialTheme.typography.bodySmall, color = SpotTheme.SecondaryInk)
                } else {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(SpotTheme.Surface)
                            .border(1.dp, SpotTheme.Hairline, RoundedCornerShape(14.dp))
                    ) {
                        catalog.categories.forEachIndexed { index, category ->
                            val count = catalog.places.count { category.id in it.categoryIds }
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable { onEditCategory(category.id) }
                                    .padding(horizontal = 13.dp, vertical = 12.dp)
                                    .semantics { contentDescription = "Edit list ${category.name}" },
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(11.dp)
                            ) {
                                Box(
                                    Modifier
                                        .size(14.dp)
                                        .clip(CircleShape)
                                        .background(colorFromHex(category.colorHex))
                                )
                                Text(category.name, style = MaterialTheme.typography.titleSmall, color = SpotTheme.Ink, modifier = Modifier.weight(1f))
                                Text("$count", style = MaterialTheme.typography.labelMedium, color = SpotTheme.SecondaryInk)
                                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = SpotTheme.TertiaryInk, modifier = Modifier.size(18.dp))
                            }
                            if (index != catalog.categories.lastIndex) {
                                HorizontalDivider(color = SpotTheme.Hairline)
                            }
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
                            .clickable(enabled = newListName.trim().isNotEmpty()) { addList() },
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Rounded.Add, contentDescription = "Create list", tint = Color.White)
                    }
                }
            }
        }

        SpotmarkCard(modifier = Modifier.fillMaxWidth()) {
            Column(modifier = Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SectionLabel("Data")
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.Top) {
                    Icon(Icons.Rounded.Lock, contentDescription = null, tint = SpotTheme.Teal, modifier = Modifier.size(19.dp))
                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text("On this device", style = MaterialTheme.typography.titleSmall, color = SpotTheme.Ink)
                        Text(
                            "Stored in Spotmark's private app storage. Nothing is uploaded unless you enable an AI provider and tap Suggest.",
                            style = MaterialTheme.typography.bodySmall,
                            color = SpotTheme.SecondaryInk
                        )
                    }
                }
                HorizontalDivider(color = SpotTheme.Hairline)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(8.dp))
                        .clickable { showResetConfirm = true }
                        .padding(vertical = 4.dp)
                        .semantics { contentDescription = "Reset library" },
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Icon(Icons.Rounded.Delete, contentDescription = null, tint = SpotTheme.Danger, modifier = Modifier.size(18.dp))
                    Text("Reset library", style = MaterialTheme.typography.labelLarge, color = SpotTheme.Danger)
                }
            }
        }

        SpotmarkCard(modifier = Modifier.fillMaxWidth()) {
            Column(modifier = Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(11.dp)) {
                SectionLabel("About Spotmark")
                Row(horizontalArrangement = Arrangement.spacedBy(11.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        modifier = Modifier
                            .size(38.dp)
                            .clip(RoundedCornerShape(11.dp))
                            .background(SpotTheme.Ink),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(Icons.Rounded.LocationOn, contentDescription = null, tint = SpotTheme.AccentSoft, modifier = Modifier.size(22.dp))
                    }
                    Column {
                        Text("Spotmark 0.1.0", style = MaterialTheme.typography.titleSmall, color = SpotTheme.Ink)
                        Text("Local-first MVP · Android", style = MaterialTheme.typography.bodySmall, color = SpotTheme.SecondaryInk)
                    }
                }
                AboutLine("No Google sign-in, no live two-way sync with Google Saved Lists, and no scraping or automation of private lists.")
                AboutLine("Public maps.app.goo.gl links are expanded once to read the place. Ambiguous or inactive links ask for a name instead of guessing.")
                AboutLine("Google Maps buttons open Google Maps directly when it is installed (turn-by-turn for places with coordinates); otherwise a universal link opens in your browser.")
                AboutLine("The map uses OpenStreetMap tiles and needs a network connection to draw map imagery; saved pins and all other features remain available offline.")
                AboutLine("Places, lists, tags and notes live in a local JSON file; the optional AI provider is the only outbound request besides public Google Maps links and map tiles.")
            }
        }
    }

    if (showResetConfirm) {
        AlertDialog(
            onDismissRequest = { showResetConfirm = false },
            containerColor = SpotTheme.Surface,
            title = { Text("Reset Spotmark?", style = MaterialTheme.typography.titleLarge, color = SpotTheme.Ink) },
            text = {
                Text(
                    "This deletes all places and custom lists on this device and restores the starter lists. It cannot be undone. Google Maps and Takeout files are not changed.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = SpotTheme.SecondaryInk
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    showResetConfirm = false
                    viewModel.resetAll()
                }) { Text("Reset everything", color = SpotTheme.Danger) }
            },
            dismissButton = {
                TextButton(onClick = { showResetConfirm = false }) { Text("Cancel", color = SpotTheme.SecondaryInk) }
            }
        )
    }
}

@Composable
private fun AboutLine(text: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top) {
        Box(
            modifier = Modifier
                .padding(top = 6.dp)
                .size(4.dp)
                .clip(CircleShape)
                .background(SpotTheme.Accent)
        )
        Text(text, style = MaterialTheme.typography.bodySmall, color = SpotTheme.SecondaryInk, modifier = Modifier.weight(1f))
    }
}

@Composable
fun CategoryEditScreen(
    viewModel: SpotmarkViewModel,
    categoryId: String,
    onDone: () -> Unit
) {
    val category = viewModel.catalog.categories.firstOrNull { it.id == categoryId }
    if (category == null) {
        LaunchedEffect(Unit) { onDone() }
        return
    }
    var name by remember(categoryId) { mutableStateOf(category.name) }
    var colorHex by remember(categoryId) { mutableStateOf(category.colorHex) }
    var errorMessage by remember { mutableStateOf<String?>(null) }
    var showDeleteConfirm by remember { mutableStateOf(false) }
    val placeCount = viewModel.catalog.places.count { category.id in it.categoryIds }

    fun save() {
        errorMessage = null
        val clean = name.trim()
        if (clean.isEmpty()) {
            errorMessage = "Add a list name before saving."
            return
        }
        if (viewModel.catalog.categories.any { it.id != category.id && TextNormalizer.fold(it.name) == TextNormalizer.fold(clean) }) {
            errorMessage = "Another list already uses that name."
            return
        }
        viewModel.updateCategory(category.copy(name = clean, colorHex = colorHex))
        onDone()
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
            TextButton(onClick = onDone) {
                Text("Cancel", style = MaterialTheme.typography.labelLarge, color = SpotTheme.SecondaryInk)
            }
            Text("Edit list", style = MaterialTheme.typography.titleMedium, color = SpotTheme.Ink, modifier = Modifier.weight(1f))
            Spacer(Modifier.width(56.dp))
        }

        Column(
            modifier = Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(top = 10.dp, bottom = 20.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp)
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                SectionLabel("Preview")
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    CategoryPill(
                        name = name.trim().ifEmpty { "List name" },
                        colorHex = colorHex,
                        selected = true
                    )
                    Text(
                        "$placeCount ${if (placeCount == 1) "place" else "places"}",
                        style = MaterialTheme.typography.labelMedium,
                        color = SpotTheme.SecondaryInk
                    )
                }
            }

            SpotField(
                value = name,
                onValueChange = { name = it },
                placeholder = "List name",
                label = "List name",
                semanticLabel = "List name",
                keyboardOptions = KeyboardOptions(autoCorrectEnabled = false)
            )

            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionLabel("Color")
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    CategoryPalette.colors.chunked(4).forEach { rowColors ->
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            rowColors.forEach { hex ->
                                Box(
                                    modifier = Modifier.weight(1f),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(58.dp)
                                            .clip(CircleShape)
                                            .clickable { colorHex = hex }
                                            .semantics { contentDescription = "Color $hex" },
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Box(
                                            Modifier
                                                .size(46.dp)
                                                .clip(CircleShape)
                                                .background(colorFromHex(hex))
                                        )
                                        if (colorHex.equals(hex, ignoreCase = true)) {
                                            Box(
                                                Modifier
                                                    .size(54.dp)
                                                    .clip(CircleShape)
                                                    .border(2.5.dp, SpotTheme.Ink, CircleShape)
                                            )
                                            Icon(Icons.Rounded.Check, contentDescription = "Selected", tint = Color.White, modifier = Modifier.size(20.dp))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            errorMessage?.let {
                Text(it, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = SpotTheme.Danger)
            }
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .background(SpotTheme.Background)
                .padding(horizontal = 20.dp)
                .padding(top = 10.dp, bottom = 10.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            HorizontalDivider(color = SpotTheme.Hairline, modifier = Modifier.padding(bottom = 4.dp))
            SpotPrimaryButton(text = "Save list", onClick = { save() }, icon = Icons.Rounded.Check)
            TextButton(
                onClick = { showDeleteConfirm = true },
                modifier = Modifier.fillMaxWidth()
            ) {
                Icon(Icons.Rounded.Delete, contentDescription = null, tint = SpotTheme.Danger, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(7.dp))
                Text("Delete list", style = MaterialTheme.typography.labelLarge, color = SpotTheme.Danger)
            }
        }
    }

    if (showDeleteConfirm) {
        AlertDialog(
            onDismissRequest = { showDeleteConfirm = false },
            containerColor = SpotTheme.Surface,
            title = { Text("Delete “${category.name}”?", style = MaterialTheme.typography.titleLarge, color = SpotTheme.Ink) },
            text = {
                Text(
                    "The list is removed from $placeCount ${if (placeCount == 1) "place" else "places"}. The places themselves stay in your library.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = SpotTheme.SecondaryInk
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    showDeleteConfirm = false
                    viewModel.deleteCategory(category.id)
                    onDone()
                }) { Text("Delete list", color = SpotTheme.Danger) }
            },
            dismissButton = {
                TextButton(onClick = { showDeleteConfirm = false }) { Text("Cancel", color = SpotTheme.SecondaryInk) }
            }
        )
    }
}
