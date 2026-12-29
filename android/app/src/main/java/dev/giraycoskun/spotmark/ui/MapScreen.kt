package dev.giraycoskun.spotmark.ui

import android.content.Context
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Directions
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.LocationOn
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import dev.giraycoskun.spotmark.core.Place
import dev.giraycoskun.spotmark.core.TextNormalizer
import org.osmdroid.config.Configuration
import org.osmdroid.events.MapEventsReceiver
import org.osmdroid.tileprovider.tilesource.TileSourceFactory
import org.osmdroid.util.BoundingBox
import org.osmdroid.util.GeoPoint
import org.osmdroid.views.MapView
import org.osmdroid.views.overlay.MapEventsOverlay
import org.osmdroid.views.overlay.Marker
import org.osmdroid.views.CustomZoomButtonsController
import org.osmdroid.views.overlay.gestures.RotationGestureOverlay

@Composable
fun MapScreen(
    viewModel: SpotmarkViewModel,
    initialTag: String?,
    initialPlaceName: String?,
    onOpenDetail: (String) -> Unit
) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val catalog = viewModel.catalog
    val allTags = remember(catalog) { catalog.allTags() }
    var selectedTag by rememberSaveable { mutableStateOf(initialTag) }
    var selectedPlaceId by rememberSaveable { mutableStateOf<String?>(null) }
    var didInitialPlace by remember { mutableStateOf(false) }

    val activeTag = selectedTag?.let { tag ->
        allTags.firstOrNull { TextNormalizer.fold(it) == TextNormalizer.fold(tag) }
    }
    val mappedPlaces = remember(catalog) {
        catalog.places.filter { it.hasCoordinates }
            .sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.name })
    }
    val filteredPlaces = remember(mappedPlaces, activeTag) {
        if (activeTag == null) mappedPlaces else mappedPlaces.filter { place ->
            place.tags.any { TextNormalizer.fold(it) == TextNormalizer.fold(activeTag) }
        }
    }
    val selectedPlace = selectedPlaceId?.let { id -> filteredPlaces.firstOrNull { it.id == id } }

    LaunchedEffect(filteredPlaces, activeTag, initialPlaceName) {
        if (!didInitialPlace && initialPlaceName != null) {
            didInitialPlace = true
            val key = TextNormalizer.fold(initialPlaceName)
            selectedPlaceId = (filteredPlaces.firstOrNull { TextNormalizer.fold(it.name) == key }
                ?: filteredPlaces.firstOrNull { TextNormalizer.fold(it.name).contains(key) })?.id
        }
        if (selectedPlaceId != null && filteredPlaces.none { it.id == selectedPlaceId }) {
            selectedPlaceId = null
        }
    }

    val mapView = remember(context) { createMapView(context) }
    val onSelectState = rememberUpdatedState<(String?) -> Unit> { selectedPlaceId = it }
    val currentFiltered = rememberUpdatedState(filteredPlaces)
    val currentSelected = rememberUpdatedState(selectedPlaceId)
    val currentCatalog = rememberUpdatedState(catalog)
    val currentFitKey = rememberUpdatedState(
        (activeTag ?: "all") + "#" + filteredPlaces.joinToString("|") { "${it.id}:${it.latitude},${it.longitude}" }
    )

    DisposableEffect(lifecycleOwner, mapView) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_RESUME -> mapView.onResume()
                Lifecycle.Event.ON_PAUSE -> mapView.onPause()
                else -> Unit
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        if (lifecycleOwner.lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) mapView.onResume()
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            mapView.onPause()
            mapView.onDetach()
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(SpotTheme.Background)
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp)
                .padding(top = 10.dp, bottom = 10.dp),
            verticalAlignment = Alignment.Bottom
        ) {
            Text("Map", style = MaterialTheme.typography.displaySmall, color = SpotTheme.Ink)
            Spacer(Modifier.width(10.dp))
            Text(
                text = when {
                    mappedPlaces.isEmpty() -> "No mapped places yet"
                    activeTag != null -> "${filteredPlaces.size} tagged #$activeTag"
                    else -> "${mappedPlaces.size} mapped ${if (mappedPlaces.size == 1) "place" else "places"}"
                },
                style = MaterialTheme.typography.bodySmall,
                color = SpotTheme.SecondaryInk,
                modifier = Modifier.padding(bottom = 5.dp)
            )
        }

        if (allTags.isNotEmpty()) {
            HorizontalChipsRow(modifier = Modifier.padding(bottom = 10.dp)) {
                FilterChip(
                    title = "All tags",
                    selected = activeTag == null,
                    onClick = { selectedTag = null }
                )
                allTags.forEach { tag ->
                    TagChip(
                        name = tag,
                        selected = activeTag == tag,
                        modifier = Modifier.clip(RoundedCornerShape(50)),
                        onClick = { selectedTag = if (activeTag == tag) null else tag }
                    )
                }
            }
        }

        Box(modifier = Modifier.weight(1f).fillMaxWidth().clipToBounds()) {
            AndroidView(
                modifier = Modifier.fillMaxSize(),
                factory = { mapView },
                update = { map ->
                    val places = currentFiltered.value
                    val selected = currentSelected.value
                    val currentCatalogValue = currentCatalog.value
                    map.overlays.removeAll { it is Marker }
                    for (place in places) {
                        val coordinate = place.coordinate ?: continue
                        val categoryColor = categoryAccent(currentCatalogValue.categoriesFor(place)).toArgb()
                        val marker = Marker(map).apply {
                            position = GeoPoint(coordinate.latitude, coordinate.longitude)
                            setAnchor(Marker.ANCHOR_CENTER, Marker.ANCHOR_BOTTOM)
                            icon = PinDrawable(categoryColor, selected == place.id, context.resources.displayMetrics.density)
                            setInfoWindow(null)
                            title = place.name
                            setOnMarkerClickListener { _, _ ->
                                onSelectState.value(place.id)
                                true
                            }
                        }
                        map.overlays.add(marker)
                    }
                    val key = currentFitKey.value
                    if (map.tag != key) {
                        map.tag = key
                        if (places.isNotEmpty()) {
                            map.post { fitMapToPlaces(map, places) }
                        }
                    }
                }
            )

            Text(
                "© OpenStreetMap contributors",
                style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal, fontSize = 8.sp, lineHeight = 10.sp),
                color = SpotTheme.Ink,
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(6.dp)
                    .clip(RoundedCornerShape(5.dp))
                    .background(Color.White.copy(alpha = 0.82f))
                    .padding(horizontal = 5.dp, vertical = 2.dp)
            )

            if (mappedPlaces.isEmpty()) {
                EmptyMapCard(
                    title = "No mapped places yet",
                    body = "Places without coordinates stay in your library. Import Saved Places.json or add coordinates from Edit details to see them here.",
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .padding(horizontal = 20.dp, vertical = 18.dp)
                )
            } else if (filteredPlaces.isEmpty()) {
                EmptyMapCard(
                    title = "No mapped places tagged #${activeTag ?: ""}",
                    body = "Clear the tag filter to see all mapped places again.",
                    actionLabel = "Show all tags",
                    onAction = { selectedTag = null },
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .padding(horizontal = 20.dp, vertical = 18.dp)
                )
            }

            if (selectedPlace != null) {
                SelectedPlaceMapCard(
                    place = selectedPlace,
                    categories = catalog.categoriesFor(selectedPlace),
                    onDetails = { onOpenDetail(selectedPlace.id) },
                    onNavigate = { MapsLauncher.openNavigation(context, selectedPlace) },
                    onClose = { selectedPlaceId = null },
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .padding(horizontal = 14.dp, vertical = 12.dp)
                )
            }
        }
    }
}

private fun fitMapToPlaces(map: MapView, places: List<Place>) {
    val coordinates = places.mapNotNull { it.coordinate }
    if (coordinates.isEmpty()) return
    if (coordinates.size == 1) {
        val only = coordinates.first()
        map.controller.setCenter(GeoPoint(only.latitude, only.longitude))
        map.controller.setZoom(13.5)
        return
    }
    val north = coordinates.maxOf { it.latitude }
    val south = coordinates.minOf { it.latitude }
    val east = coordinates.maxOf { it.longitude }
    val west = coordinates.minOf { it.longitude }
    map.zoomToBoundingBox(BoundingBox(north, east, south, west), true, 76)
    map.post {
        if (map.zoomLevelDouble > 14.0) map.controller.setZoom(14.0)
    }
}

@Suppress("DEPRECATION")
private fun createMapView(context: Context): MapView {
    Configuration.getInstance().load(
        context.applicationContext,
        android.preference.PreferenceManager.getDefaultSharedPreferences(context.applicationContext)
    )
    Configuration.getInstance().userAgentValue = context.packageName
    return MapView(context).apply {
        setTileSource(TileSourceFactory.MAPNIK)
        setMultiTouchControls(true)
        zoomController.setVisibility(CustomZoomButtonsController.Visibility.NEVER)
        minZoomLevel = 2.0
        maxZoomLevel = 19.0
        controller.setZoom(5.0)
        controller.setCenter(GeoPoint(39.5, -8.0))
        val rotation = RotationGestureOverlay(this)
        rotation.isEnabled = false
        overlays.add(rotation)
    }
}

@Composable
private fun SelectedPlaceMapCard(
    place: Place,
    categories: List<dev.giraycoskun.spotmark.core.Category>,
    onDetails: () -> Unit,
    onNavigate: () -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier
) {
    SpotmarkCard(modifier = modifier.fillMaxWidth(), cornerRadius = 22.dp) {
        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(11.dp)) {
            Row(verticalAlignment = Alignment.Top) {
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(place.name, style = MaterialTheme.typography.titleLarge, color = SpotTheme.Ink)
                    if (place.displayLocation.isNotBlank()) {
                        Text(place.displayLocation, style = MaterialTheme.typography.bodySmall, color = SpotTheme.SecondaryInk)
                    }
                }
                IconButton(onClick = onClose, modifier = Modifier.size(34.dp)) {
                    Icon(Icons.Rounded.Close, contentDescription = "Close place card", tint = SpotTheme.TertiaryInk)
                }
            }
            if (categories.isNotEmpty() || place.tags.isNotEmpty()) {
                FlowRowCompat(horizontalSpacing = 6.dp, verticalSpacing = 6.dp) {
                    categories.take(2).forEach { CategoryPill(category = it) }
                    place.tags.take(3).forEach { TagChip(name = it) }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                SpotSecondaryButton(
                    text = "Details",
                    onClick = onDetails,
                    modifier = Modifier.weight(1f),
                    icon = Icons.Rounded.Info
                )
                SpotPrimaryButton(
                    text = "Navigate",
                    onClick = onNavigate,
                    modifier = Modifier.weight(1f),
                    icon = Icons.Rounded.Directions
                )
            }
        }
    }
}

@Composable
private fun EmptyMapCard(
    title: String,
    body: String,
    modifier: Modifier = Modifier,
    actionLabel: String? = null,
    onAction: (() -> Unit)? = null
) {
    SpotmarkCard(modifier = modifier.fillMaxWidth(), cornerRadius = 20.dp) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(18.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(7.dp)
        ) {
            Icon(Icons.Rounded.LocationOn, contentDescription = null, tint = SpotTheme.TertiaryInk, modifier = Modifier.size(28.dp))
            Text(title, style = MaterialTheme.typography.titleMedium, color = SpotTheme.Ink, textAlign = TextAlign.Center)
            Text(body, style = MaterialTheme.typography.bodySmall, color = SpotTheme.SecondaryInk, textAlign = TextAlign.Center)
            if (actionLabel != null && onAction != null) {
                TextButton(onClick = onAction) {
                    Text(actionLabel, style = MaterialTheme.typography.labelLarge, color = SpotTheme.Accent)
                }
            }
        }
    }
}
