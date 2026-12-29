package dev.giraycoskun.spotmark.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.FileDownload
import androidx.compose.material.icons.rounded.LocationOn
import androidx.compose.material.icons.rounded.Map
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import dev.giraycoskun.spotmark.core.ImportBatch
import dev.giraycoskun.spotmark.core.ImportSummary

private data class EditRequest(val placeId: String?)

private data class BottomTab(val key: String, val label: String, val icon: ImageVector)

private val bottomTabs = listOf(
    BottomTab("places", "Places", Icons.Rounded.LocationOn),
    BottomTab("map", "Map", Icons.Rounded.Map),
    BottomTab("import", "Import", Icons.Rounded.FileDownload),
    BottomTab("settings", "Settings", Icons.Rounded.Tune)
)

@Composable
fun SpotmarkRoot(
    viewModel: SpotmarkViewModel,
    initialTab: String = "places",
    initialSearch: String? = null,
    initialPlaceName: String? = null,
    initialMapTag: String? = null,
    initialMapPlaceName: String? = null
) {
    var selectedTab by rememberSaveable { mutableStateOf(initialTab) }
    var detailPlaceId by rememberSaveable { mutableStateOf<String?>(null) }
    var editRequest by remember { mutableStateOf<EditRequest?>(null) }
    var importPreviewBatch by remember { mutableStateOf<ImportBatch?>(null) }
    var lastImport by remember { mutableStateOf<Pair<ImportSummary, String>?>(null) }
    var categoryEditorId by remember { mutableStateOf<String?>(null) }
    var appliedInitialPlace by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        if (!appliedInitialPlace) {
            appliedInitialPlace = true
            if (initialPlaceName != null) {
                detailPlaceId = viewModel.findPlaceByName(initialPlaceName)?.id
            }
        }
    }

    Box(modifier = Modifier.fillMaxSize().background(SpotTheme.Background)) {
        if (detailPlaceId != null) {
            BackHandler { detailPlaceId = null }
            PlaceDetailScreen(
                placeId = detailPlaceId!!,
                viewModel = viewModel,
                onBack = { detailPlaceId = null },
                onEdit = { editRequest = EditRequest(detailPlaceId) },
                onDeleted = { detailPlaceId = null }
            )
        } else {
            Scaffold(
                containerColor = SpotTheme.Background,
                bottomBar = {
                    SpotmarkBottomBar(
                        selectedTab = selectedTab,
                        onSelect = { selectedTab = it }
                    )
                }
            ) { padding ->
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(padding)
                        .background(SpotTheme.Background)
                ) {
                    when (selectedTab) {
                        "map" -> MapScreen(
                            viewModel = viewModel,
                            initialTag = initialMapTag,
                            initialPlaceName = initialMapPlaceName,
                            onOpenDetail = { detailPlaceId = it }
                        )
                        "import" -> ImportScreen(
                            viewModel = viewModel,
                            lastImport = lastImport,
                            onPreview = { importPreviewBatch = it }
                        )
                        "settings" -> SettingsScreen(
                            viewModel = viewModel,
                            onEditCategory = { categoryEditorId = it }
                        )
                        else -> PlacesScreen(
                            viewModel = viewModel,
                            initialSearch = initialSearch,
                            onOpenPlace = { detailPlaceId = it },
                            onAddPlace = { editRequest = EditRequest(null) },
                            onOpenImport = { selectedTab = "import" }
                        )
                    }
                }
            }
        }

        editRequest?.let { request ->
            BackHandler { editRequest = null }
            PlaceEditScreen(
                viewModel = viewModel,
                placeId = request.placeId,
                onDone = { editRequest = null },
                onCancel = { editRequest = null }
            )
        }

        importPreviewBatch?.let { batch ->
            BackHandler { importPreviewBatch = null }
            ImportPreviewScreen(
                viewModel = viewModel,
                batch = batch,
                onCancel = { importPreviewBatch = null },
                onImported = { summary ->
                    lastImport = summary to batch.fileNames.joinToString(" · ")
                    importPreviewBatch = null
                }
            )
        }

        categoryEditorId?.let { categoryId ->
            BackHandler { categoryEditorId = null }
            CategoryEditScreen(
                viewModel = viewModel,
                categoryId = categoryId,
                onDone = { categoryEditorId = null }
            )
        }

        val shareState = viewModel.shareState
        if (shareState !is ShareState.None) {
            BackHandler { viewModel.dismissShare() }
            ShareReviewScreen(viewModel = viewModel, state = shareState)
        }
    }
}

@Composable
private fun SpotmarkBottomBar(selectedTab: String, onSelect: (String) -> Unit) {
    Column {
        HorizontalDivider(color = SpotTheme.Hairline)
        NavigationBar(
            containerColor = SpotTheme.Surface,
            tonalElevation = 0.dp
        ) {
            bottomTabs.forEach { tab ->
                NavigationBarItem(
                    selected = selectedTab == tab.key,
                    onClick = { onSelect(tab.key) },
                    icon = { Icon(tab.icon, contentDescription = tab.label) },
                    label = { Text(tab.label, style = MaterialTheme.typography.labelSmall) },
                    colors = NavigationBarItemDefaults.colors(
                        selectedIconColor = SpotTheme.Accent,
                        selectedTextColor = SpotTheme.Accent,
                        indicatorColor = SpotTheme.AccentSoft,
                        unselectedIconColor = SpotTheme.SecondaryInk,
                        unselectedTextColor = SpotTheme.SecondaryInk
                    )
                )
            }
        }
    }
}
