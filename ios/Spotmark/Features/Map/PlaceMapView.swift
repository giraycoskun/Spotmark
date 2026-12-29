import SwiftUI
import MapKit

struct PlaceMapView: View {
    @EnvironmentObject private var store: SpotmarkStore
    @Environment(\.openURL) private var openURL

    let initialPlaceName: String?

    @State private var path: [String] = []
    @State private var selectedTag: String?
    @State private var selectedPlaceId: String?
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var didFitInitially = false
    @State private var didApplyInitialSelection = false

    init(initialTag: String? = nil, initialPlaceName: String? = nil) {
        self.initialPlaceName = initialPlaceName
        _selectedTag = State(initialValue: initialTag)
    }

    private var allTags: [String] {
        store.catalog.allTags()
    }

    private var activeTag: String? {
        guard let selectedTag, allTags.contains(where: { TextNormalizer.fold($0) == TextNormalizer.fold(selectedTag) }) else {
            return nil
        }
        return allTags.first { TextNormalizer.fold($0) == TextNormalizer.fold(selectedTag) }
    }

    private var mappedPlaces: [Place] {
        store.catalog.places
            .filter { $0.hasCoordinates }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var filteredPlaces: [Place] {
        guard let activeTag else { return mappedPlaces }
        let key = TextNormalizer.fold(activeTag)
        return mappedPlaces.filter { place in
            place.tags.contains { TextNormalizer.fold($0) == key }
        }
    }

    private var selectedPlace: Place? {
        guard let selectedPlaceId else { return nil }
        return filteredPlaces.first { $0.id == selectedPlaceId }
    }

    private var filterKey: String {
        let placesKey = filteredPlaces.map { place in
            "\(place.id):\(place.latitude ?? 0),\(place.longitude ?? 0)"
        }.joined(separator: "|")
        return "\(activeTag ?? "all")#\(placesKey)"
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                SpotmarkTheme.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    header
                    tagBar
                    ZStack(alignment: .bottom) {
                        map
                        if mappedPlaces.isEmpty {
                            noCoordinatesCard
                        } else if filteredPlaces.isEmpty {
                            emptyTagCard
                        }
                        if let selectedPlace {
                            selectedPlaceCard(selectedPlace)
                                .padding(.horizontal, 14)
                                .padding(.bottom, 16)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                    .animation(.easeInOut(duration: 0.22), value: selectedPlaceId)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { placeId in
                PlaceDetailView(placeId: placeId)
            }
            .onAppear {
                if !didFitInitially {
                    didFitInitially = true
                    fitCamera(animated: false)
                    if !didApplyInitialSelection {
                        didApplyInitialSelection = true
                        applyInitialSelectionIfNeeded()
                    }
                }
            }
            .onChange(of: filterKey) { _, _ in
                fitCamera(animated: true)
                if let selectedPlaceId, !filteredPlaces.contains(where: { $0.id == selectedPlaceId }) {
                    self.selectedPlaceId = nil
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("Map")
                .font(.system(size: 29, weight: .bold, design: .rounded))
                .foregroundStyle(SpotmarkTheme.ink)
            Text(mapSubtitle)
                .font(.caption.weight(.medium))
                .foregroundStyle(SpotmarkTheme.secondaryInk)
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    private var mapSubtitle: String {
        let mapped = mappedPlaces.count
        if mapped == 0 { return "No mapped places yet" }
        if let activeTag {
            return "\(filteredPlaces.count) tagged #\(activeTag)"
        }
        return "\(mapped) mapped \(mapped == 1 ? "place" : "places")"
    }

    @ViewBuilder
    private var tagBar: some View {
        if !allTags.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    SpotmarkFilterChip(title: "All tags", isSelected: activeTag == nil) {
                        selectedTag = nil
                    }
                    .accessibilityIdentifier("map.tag.all")
                    ForEach(allTags, id: \.self) { tag in
                        Button {
                            selectedTag = (activeTag == tag) ? nil : tag
                        } label: {
                            SpotmarkTagChip(name: tag, selected: activeTag == tag)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("map.tag.\(tag)")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 2)
            }
            .padding(.bottom, 10)
        }
    }

    private var map: some View {
        Map(position: $cameraPosition) {
            ForEach(filteredPlaces) { place in
                if let coordinate = place.coordinate {
                    Annotation(
                        place.name,
                        coordinate: CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude),
                        anchor: .bottom
                    ) {
                        Button {
                            selectedPlaceId = place.id
                        } label: {
                            mapPin(place)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Show \(place.name) on map")
                        .accessibilityIdentifier("map.pin.\(place.name)")
                    }
                }
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted))
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private func mapPin(_ place: Place) -> some View {
        let isSelected = selectedPlaceId == place.id
        let color = store.catalog.categories(for: place).first?.color ?? SpotmarkTheme.accent
        return ZStack {
            Circle()
                .fill(color)
                .frame(width: isSelected ? 38 : 30, height: isSelected ? 38 : 30)
                .overlay(
                    Circle()
                        .stroke(Color.white, lineWidth: isSelected ? 3 : 2.2)
                )
                .shadow(color: Color.black.opacity(0.22), radius: 4, x: 0, y: 2)
            Image(systemName: "mappin")
                .font(.system(size: isSelected ? 16 : 13, weight: .bold))
                .foregroundStyle(Color.white)
        }
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: selectedPlaceId)
    }

    private func selectedPlaceCard(_ place: Place) -> some View {
        let categories = store.catalog.categories(for: place)
        let navigationURL = GoogleMapsNavigation.navigationURL(for: place)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(place.name)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(SpotmarkTheme.ink)
                        .lineLimit(2)
                    if !place.displayLocation.isEmpty {
                        Text(place.displayLocation)
                            .font(.caption)
                            .foregroundStyle(SpotmarkTheme.secondaryInk)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 6)
                Button {
                    selectedPlaceId = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(SpotmarkTheme.tertiaryInk)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close place card")
            }

            if !categories.isEmpty || !place.tags.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(categories.prefix(2)) { category in
                        SpotmarkCategoryPill(category: category)
                    }
                    ForEach(Array(place.tags.prefix(3)), id: \.self) { tag in
                        SpotmarkTagChip(name: tag)
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    path.append(place.id)
                } label: {
                    Label("Details", systemImage: "info.circle")
                }
                .buttonStyle(SpotmarkSecondaryButtonStyle())
                .accessibilityIdentifier("map.details")

                Button {
                    if let navigationURL { openURL(navigationURL) }
                } label: {
                    Label("Navigate", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                }
                .buttonStyle(SpotmarkPrimaryButtonStyle())
                .disabled(navigationURL == nil)
                .opacity(navigationURL == nil ? 0.45 : 1)
                .accessibilityIdentifier("map.navigate")
            }
        }
        .padding(16)
        .spotmarkCard(cornerRadius: 22)
    }

    private var noCoordinatesCard: some View {
        VStack(spacing: 9) {
            Image(systemName: "mappin.slash")
                .font(.title2.weight(.semibold))
                .foregroundStyle(SpotmarkTheme.tertiaryInk)
            Text("No mapped places yet")
                .font(.headline.weight(.bold))
                .fontDesign(.rounded)
                .foregroundStyle(SpotmarkTheme.ink)
            Text("Places without coordinates stay in your library. Import Saved Places.json or add coordinates from Edit details to see them here.")
                .font(.footnote)
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .spotmarkCard(cornerRadius: 20)
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
    }

    private var emptyTagCard: some View {
        VStack(spacing: 8) {
            Text("No mapped places tagged #\(activeTag ?? "")")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(SpotmarkTheme.ink)
                .multilineTextAlignment(.center)
            Button("Show all tags") {
                selectedTag = nil
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(SpotmarkTheme.accent)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .spotmarkCard(cornerRadius: 18)
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
    }

    private func fitCamera(animated: Bool) {
        let region = regionCovering(filteredPlaces)
        if animated {
            withAnimation(.easeInOut(duration: 0.35)) {
                cameraPosition = .region(region)
            }
        } else {
            cameraPosition = .region(region)
        }
    }

    private func regionCovering(_ places: [Place]) -> MKCoordinateRegion {
        let coordinates = places.compactMap(\.coordinate)
        guard !coordinates.isEmpty else {
            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 39.5, longitude: -8.0),
                span: MKCoordinateSpan(latitudeDelta: 12, longitudeDelta: 12)
            )
        }
        let latitudes = coordinates.map(\.latitude)
        let longitudes = coordinates.map(\.longitude)
        let minLat = latitudes.min() ?? 0
        let maxLat = latitudes.max() ?? 0
        let minLng = longitudes.min() ?? 0
        let maxLng = longitudes.max() ?? 0
        let center = CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLng + maxLng) / 2)
        let latDelta = max((maxLat - minLat) * 1.55, 0.035)
        let lngDelta = max((maxLng - minLng) * 1.55, 0.035)
        return MKCoordinateRegion(
            center: center,
            span: MKCoordinateSpan(latitudeDelta: min(latDelta, 150), longitudeDelta: min(lngDelta, 340))
        )
    }

    private func applyInitialSelectionIfNeeded() {
        guard let initialPlaceName else { return }
        let key = TextNormalizer.fold(initialPlaceName)
        if let place = filteredPlaces.first(where: { TextNormalizer.fold($0.name) == key })
            ?? filteredPlaces.first(where: { TextNormalizer.fold($0.name).contains(key) }) {
            selectedPlaceId = place.id
        }
    }
}
