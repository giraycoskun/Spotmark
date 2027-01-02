import SwiftUI

struct PlacesView: View {
    @EnvironmentObject private var store: SpotmarkStore
    @Environment(\.openURL) private var openURL

    let openPlaceName: String?
    let onOpenImport: () -> Void
    let onIncomingLink: (String) -> Void

    @State private var path: [String] = []
    @State private var searchText: String
    @State private var selectedCategoryId: String?
    @State private var showAddSheet = false
    @State private var showPasteSheet = false
    @State private var sampleError: String?
    @State private var didOpenLaunchPlace = false

    init(
        initialSearch: String? = nil,
        openPlaceName: String? = nil,
        onOpenImport: @escaping () -> Void = {},
        onIncomingLink: @escaping (String) -> Void = { _ in }
    ) {
        self.openPlaceName = openPlaceName
        self.onOpenImport = onOpenImport
        self.onIncomingLink = onIncomingLink
        _searchText = State(initialValue: initialSearch ?? "")
    }

    private var usedCategories: [Category] {
        store.catalog.categories.filter { category in
            store.catalog.places.contains { $0.categoryIds.contains(category.id) }
        }
    }

    private var activeCategoryId: String? {
        guard let selectedCategoryId, usedCategories.contains(where: { $0.id == selectedCategoryId }) else {
            return nil
        }
        return selectedCategoryId
    }

    private var displayedPlaces: [Place] {
        let base: [Place]
        if let activeCategoryId {
            base = store.catalog.places.filter { $0.categoryIds.contains(activeCategoryId) }
        } else {
            base = store.catalog.places
        }
        let query = searchText.trimmed
        if query.isEmpty {
            return base.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
        return FuzzySearch.rank(places: base, categories: store.catalog.categories, query: query)
    }

    private var isFiltering: Bool {
        !searchText.trimmed.isEmpty || activeCategoryId != nil
    }

    private var subtitle: String {
        let count = store.catalog.places.count
        guard count > 0 else { return "Local-first places from Google Maps" }
        let cities = Set(store.catalog.places.map { $0.city.trimmed }.filter { !$0.isEmpty }).count
        let placePart = "\(count) \(count == 1 ? "place" : "places")"
        return cities > 0 ? "\(placePart) · \(cities) \(cities == 1 ? "city" : "cities")" : placePart
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                SpotmarkTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        if store.catalog.places.isEmpty {
                            emptyLibraryState
                                .padding(.horizontal, 20)
                                .padding(.top, 8)
                        } else {
                            searchAndFilters
                            resultHeader
                            if displayedPlaces.isEmpty {
                                emptyFilterState
                                    .padding(.horizontal, 20)
                                    .padding(.top, 8)
                            } else {
                                LazyVStack(spacing: 12) {
                                    ForEach(displayedPlaces) { place in
                                        PlaceCard(
                                            place: place,
                                            categories: store.catalog.categories(for: place),
                                            onOpen: { path.append(place.id) },
                                            onNavigate: { navigate(place) }
                                        )
                                    }
                                }
                                .padding(.horizontal, 20)
                                .padding(.top, 4)
                            }
                        }
                    }
                    .padding(.bottom, 28)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { placeId in
                PlaceDetailView(placeId: placeId)
            }
            .sheet(isPresented: $showAddSheet) {
                NavigationStack {
                    PlaceEditView(mode: .add)
                }
                .environmentObject(store)
            }
            .sheet(isPresented: $showPasteSheet) {
                PasteLinkSheet()
                    .environmentObject(store)
            }
            .task {
                openLaunchPlaceIfNeeded()
            }
            .onChange(of: usedCategories.map(\.id)) { _, ids in
                if let selectedCategoryId, !ids.contains(selectedCategoryId) {
                    self.selectedCategoryId = nil
                }
            }
            .alert("Sample library", isPresented: Binding(
                get: { sampleError != nil },
                set: { if !$0 { sampleError = nil } }
            )) {
                Button("OK", role: .cancel) { sampleError = nil }
            } message: {
                Text(sampleError ?? "")
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(SpotmarkTheme.ink)
                    .frame(width: 44, height: 44)
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(SpotmarkTheme.accentSoft)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("Spotmark")
                    .font(.system(size: 29, weight: .bold, design: .rounded))
                    .foregroundStyle(SpotmarkTheme.ink)
                Text(subtitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
                    .accessibilityIdentifier("places.subtitle")
            }
            Spacer(minLength: 8)
            Button {
                onOpenImport()
            } label: {
                ZStack {
                    Circle()
                        .fill(SpotmarkTheme.surface)
                        .frame(width: 42, height: 42)
                        .overlay(Circle().stroke(SpotmarkTheme.hairline, lineWidth: 1))
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(SpotmarkTheme.ink)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open import")
            .accessibilityIdentifier("places.import")

            Menu {
                Button {
                    showPasteSheet = true
                } label: {
                    Label("Paste Google Maps link", systemImage: "doc.on.clipboard")
                }
                Button {
                    showAddSheet = true
                } label: {
                    Label("Add place manually", systemImage: "square.and.pencil")
                }
            } label: {
                ZStack {
                    Circle()
                        .fill(SpotmarkTheme.accent)
                        .frame(width: 42, height: 42)
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color.white)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add a place")
            .accessibilityIdentifier("places.add")
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 18)
    }

    private var searchAndFilters: some View {
        VStack(alignment: .leading, spacing: 12) {
            SpotmarkSearchField(text: $searchText)
                .padding(.horizontal, 20)
            if !usedCategories.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        SpotmarkFilterChip(title: "All \(store.catalog.places.count)", isSelected: activeCategoryId == nil) {
                            selectedCategoryId = nil
                        }
                        .accessibilityIdentifier("filter.all")
                        ForEach(usedCategories) { category in
                            Button {
                                selectedCategoryId = activeCategoryId == category.id ? nil : category.id
                            } label: {
                                SpotmarkCategoryPill(category: category, selected: activeCategoryId == category.id)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("filter.\(category.name)")
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var resultHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(isFiltering ? "\(displayedPlaces.count) \(displayedPlaces.count == 1 ? "result" : "results")" : "All places")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(SpotmarkTheme.ink)
            if isFiltering && !searchText.trimmed.isEmpty {
                Text("fuzzy search")
                    .font(.caption)
                    .foregroundStyle(SpotmarkTheme.tertiaryInk)
            }
            Spacer()
            if isFiltering {
                Button("Clear") {
                    searchText = ""
                    selectedCategoryId = nil
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SpotmarkTheme.accent)
                .accessibilityIdentifier("places.clearFilters")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 10)
    }

    private var emptyLibraryState: some View {
        VStack(alignment: .leading, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(SpotmarkTheme.accentSoft)
                    .frame(width: 76, height: 76)
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(SpotmarkTheme.accent)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Your Google Maps places, finally searchable.")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(SpotmarkTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Save places from the share sheet or a copied link, or import Google Takeout lists. Tags, notes, lists and search stay on this device.")
                    .font(.subheadline)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 11) {
                tipRow(icon: "square.and.arrow.up", text: "In Google Maps, copy a place link or use Share → Save to Spotmark.")
                tipRow(icon: "square.and.arrow.down", text: "Import Saved list CSVs or Saved Places.json from Takeout.")
                tipRow(icon: "magnifyingglass", text: "Search by name, city, list, tag or note, even with typos.")
            }

            VStack(spacing: 8) {
                Button {
                    onOpenImport()
                } label: {
                    Label("Import Google Takeout", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(SpotmarkPrimaryButtonStyle())
                .accessibilityIdentifier("places.empty.import")

                Button {
                    showPasteSheet = true
                } label: {
                    Label("Paste a Google Maps link", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(SpotmarkSecondaryButtonStyle())
                .accessibilityIdentifier("places.empty.pasteLink")

                Button {
                    loadSampleLibrary()
                } label: {
                    Label("Load sample library", systemImage: "sparkles")
                }
                .buttonStyle(SpotmarkSecondaryButtonStyle())
                .accessibilityIdentifier("places.empty.loadSamples")

                Button("Add a place manually") {
                    showAddSheet = true
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SpotmarkTheme.accent)
                .accessibilityIdentifier("places.empty.addManual")
            }
        }
        .padding(22)
        .spotmarkCard(cornerRadius: 24)
    }

    private func tipRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.footnote.weight(.bold))
                .foregroundStyle(SpotmarkTheme.teal)
                .frame(width: 20)
                .padding(.top, 1)
            Text(text)
                .font(.footnote)
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var emptyFilterState: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.title2.weight(.semibold))
                .foregroundStyle(SpotmarkTheme.tertiaryInk)
            Text("No places match")
                .font(.headline.weight(.bold))
                .fontDesign(.rounded)
                .foregroundStyle(SpotmarkTheme.ink)
            Text("Try a shorter word, a city, a tag or a note. Fuzzy search tolerates small typos.")
                .font(.footnote)
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .multilineTextAlignment(.center)
            Button("Clear search and filters") {
                searchText = ""
                selectedCategoryId = nil
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(SpotmarkTheme.accent)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
        .spotmarkCard()
    }

    private func navigate(_ place: Place) {
        if let url = GoogleMapsNavigation.navigationURL(for: place) {
            openURL(url)
        }
    }

    private func loadSampleLibrary() {
        let files = SampleLibrary.bundledFiles()
        let batch = TakeoutImporter.buildBatch(files: files, sourceOverride: .sample)
        guard !batch.places.isEmpty else {
            sampleError = "The synthetic sample files are missing from this build."
            return
        }
        _ = store.importBatch(batch)
    }

    private func openLaunchPlaceIfNeeded() {
        guard !didOpenLaunchPlace, let openPlaceName else { return }
        didOpenLaunchPlace = true
        let key = TextNormalizer.fold(openPlaceName)
        if let place = store.catalog.places.first(where: { TextNormalizer.fold($0.name) == key })
            ?? store.catalog.places.first(where: { TextNormalizer.fold($0.name).contains(key) }) {
            path = [place.id]
        }
    }
}

private struct PasteLinkSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var pastedText: String?

    var body: some View {
        Group {
            if let pastedText {
                PasteReviewStage(text: pastedText, onFinish: { dismiss() })
            } else {
                NavigationStack {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("In Google Maps, tap Share on a place, choose Copy link, then paste it here.")
                            .font(.subheadline)
                            .foregroundStyle(SpotmarkTheme.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                        PasteButton(payloadType: String.self) { strings in
                            if let text = IncomingShareParser.text(fromPasted: strings.first) {
                                pastedText = text
                            }
                        }
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                        .accessibilityIdentifier("paste.link")
                        Spacer()
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SpotmarkTheme.background.ignoresSafeArea())
                    .navigationTitle("Paste a link")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Cancel") { dismiss() }
                                .foregroundStyle(SpotmarkTheme.secondaryInk)
                                .accessibilityIdentifier("paste.cancel")
                        }
                    }
                }
            }
        }
        .preferredColorScheme(.light)
    }
}

private struct PasteReviewStage: View {
    @EnvironmentObject private var store: SpotmarkStore
    @StateObject private var model: ShareInputModel
    let onFinish: () -> Void

    init(text: String, onFinish: @escaping () -> Void) {
        _model = StateObject(wrappedValue: ShareInputModel(inputText: text))
        self.onFinish = onFinish
    }

    var body: some View {
        ShareSaveView(model: model, store: store, onCancel: onFinish, onSaved: onFinish)
    }
}
