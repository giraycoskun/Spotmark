import SwiftUI
import UIKit

enum PlaceEditMode {
    case add
    case edit(Place)
}

struct PlaceEditView: View {
    @EnvironmentObject private var store: SpotmarkStore
    @Environment(\.dismiss) private var dismiss

    let mode: PlaceEditMode

    @State private var name: String
    @State private var city: String
    @State private var address: String
    @State private var latitudeText: String
    @State private var longitudeText: String
    @State private var placeId: String
    @State private var note: String
    @State private var tagsText: String
    @State private var selectedCategoryIds: [String]
    @State private var originalImportedNote: String
    @State private var newListName = ""
    @State private var errorMessage: String?
    @State private var aiConfig: SmartSuggestionConfig?
    @State private var isSuggesting = false
    @State private var suggestionMessage: String?
    @State private var suggestionIsError = false

    private static let posix = Locale(identifier: "en_US_POSIX")

    init(mode: PlaceEditMode) {
        self.mode = mode
        switch mode {
        case .add:
            _name = State(initialValue: "")
            _city = State(initialValue: "")
            _address = State(initialValue: "")
            _latitudeText = State(initialValue: "")
            _longitudeText = State(initialValue: "")
            _placeId = State(initialValue: "")
            _note = State(initialValue: "")
            _tagsText = State(initialValue: "")
            _selectedCategoryIds = State(initialValue: [])
            _originalImportedNote = State(initialValue: "")
        case .edit(let place):
            _name = State(initialValue: place.name)
            _city = State(initialValue: place.city)
            _address = State(initialValue: place.address)
            _latitudeText = State(initialValue: place.coordinate.map { String(format: "%.6f", locale: Self.posix, $0.latitude) } ?? "")
            _longitudeText = State(initialValue: place.coordinate.map { String(format: "%.6f", locale: Self.posix, $0.longitude) } ?? "")
            _placeId = State(initialValue: place.placeId)
            _note = State(initialValue: place.note)
            _tagsText = State(initialValue: place.tags.joined(separator: ", "))
            _selectedCategoryIds = State(initialValue: place.categoryIds)
            _originalImportedNote = State(initialValue: place.importedNote)
        }
    }

    private var editingPlace: Place? {
        if case .edit(let place) = mode { return place }
        return nil
    }

    private var title: String {
        editingPlace == nil ? "Add a place" : "Edit place"
    }

    var body: some View {
        ZStack {
            SpotmarkTheme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let place = editingPlace, place.needsReview {
                        reviewBanner
                    }
                    placeSection
                    coordinatesSection
                    listsSection
                    smartSection
                    notesSection
                    if let place = editingPlace {
                        Text("Source: \(place.source.label)\(place.sourceURL.isEmpty ? "" : " · link kept for reference")")
                            .font(.caption2)
                            .foregroundStyle(SpotmarkTheme.tertiaryInk)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Cancel") { dismiss() }
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
                    .accessibilityIdentifier("edit.cancel")
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(SpotmarkTheme.danger)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button {
                    save()
                } label: {
                    Label(editingPlace == nil ? "Add place" : "Save changes", systemImage: "checkmark")
                }
                .buttonStyle(SpotmarkPrimaryButtonStyle())
                .accessibilityIdentifier("edit.save")
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 10)
            .background(
                SpotmarkTheme.background
                    .overlay(alignment: .top) { Divider().overlay(SpotmarkTheme.hairline) }
            )
        }
        .onAppear {
            aiConfig = SmartSuggestions.configuredFromDefaults()
        }
    }

    private var reviewBanner: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(SpotmarkTheme.warning)
            Text("This place came from an ambiguous or incomplete link. Check the name and fill in any missing details before saving.")
                .font(.footnote.weight(.medium))
                .foregroundStyle(SpotmarkTheme.warning)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(SpotmarkTheme.warningBackground)
        )
    }

    private var placeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SpotmarkSectionLabel(text: "Place")
            labeledField("Name (required)", text: $name, placeholder: "e.g. Time Out Market Lisboa", identifier: "edit.name")
            labeledField("City", text: $city, placeholder: "e.g. Lisboa", capitalization: .words, identifier: "edit.city")
            labeledField("Address", text: $address, placeholder: "Street and postal address", capitalization: .words, identifier: "edit.address")
        }
    }

    private var coordinatesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SpotmarkSectionLabel(text: "Coordinates & Place ID")
            HStack(alignment: .top, spacing: 10) {
                labeledField("Latitude", text: $latitudeText, placeholder: "38.7069", keyboard: .numbersAndPunctuation, capitalization: .never, autocorrection: false, identifier: "edit.latitude")
                labeledField("Longitude", text: $longitudeText, placeholder: "-9.1458", keyboard: .numbersAndPunctuation, capitalization: .never, autocorrection: false, identifier: "edit.longitude")
            }
            labeledField("Place ID", text: $placeId, placeholder: "ChIJ… (optional)", capitalization: .never, autocorrection: false, identifier: "edit.placeId")
            Text("Decimal degrees. Leave both empty if you do not know them, or paste “latitude, longitude” into Latitude. A Maps feature ID is not the same as a Place ID.")
                .font(.caption)
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var listsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SpotmarkSectionLabel(text: "Lists")
            if store.catalog.categories.isEmpty {
                Text("No lists yet. Create your first one below.")
                    .font(.footnote)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(store.catalog.categories) { category in
                        Button {
                            toggleCategory(category.id)
                        } label: {
                            SpotmarkCategoryPill(category: category, selected: selectedCategoryIds.contains(category.id))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("edit.list.\(category.name)")
                    }
                }
            }
            HStack(spacing: 8) {
                TextField("New list name", text: $newListName)
                    .font(.subheadline)
                    .foregroundStyle(SpotmarkTheme.ink)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { addNewList() }
                    .formFieldBackground()
                    .accessibilityIdentifier("edit.newList")
                Button {
                    addNewList()
                } label: {
                    Image(systemName: "plus")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(Color.white)
                        .frame(width: 46, height: 46)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(SpotmarkTheme.accent.opacity(newListName.trimmed.isEmpty ? 0.4 : 1))
                        )
                }
                .buttonStyle(.plain)
                .disabled(newListName.trimmed.isEmpty)
                .accessibilityLabel("Create list")
                .accessibilityIdentifier("edit.addList")
            }
            Text("A place can belong to more than one list. Each list gets a color automatically, editable in Settings.")
                .font(.caption)
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var smartSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SpotmarkSectionLabel(text: "Smart categories (optional)")
            if let config = aiConfig {
                Button {
                    suggestCategories(config: config)
                } label: {
                    HStack(spacing: 8) {
                        if isSuggesting {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "sparkles")
                        }
                        Text(isSuggesting ? "Thinking…" : "Suggest lists with AI")
                    }
                }
                .buttonStyle(SpotmarkPrimaryButtonStyle(fill: SpotmarkTheme.teal))
                .disabled(isSuggesting || name.trimmed.isEmpty)
                .opacity(isSuggesting || name.trimmed.isEmpty ? 0.5 : 1)
                .accessibilityIdentifier("edit.suggest")
                Text("Uses \(config.model) at \(URL(string: config.baseURL)?.host ?? config.baseURL). Suggestions are added to the list chips above so you can remove any before saving.")
                    .font(.caption)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                if let suggestionMessage {
                    Text(suggestionMessage)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(suggestionIsError ? SpotmarkTheme.danger : SpotmarkTheme.teal)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("edit.suggestionMessage")
                }
            } else {
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: "sparkles")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(SpotmarkTheme.teal)
                        .padding(.top, 1)
                    Text("Optional. Add an OpenAI-compatible provider in Settings → Smart categories to suggest lists for a place. Spotmark works fully without it.")
                        .font(.footnote)
                        .foregroundStyle(SpotmarkTheme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(SpotmarkTheme.tealSoft.opacity(0.55))
                )
            }
        }
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SpotmarkSectionLabel(text: "Tags & note")
            labeledField("Tags", text: $tagsText, placeholder: "coffee, sunset, weekend", capitalization: .never, autocorrection: false, identifier: "edit.tags")
            VStack(alignment: .leading, spacing: 5) {
                fieldLabel("Personal note")
                TextField("Why did you save it?", text: $note, axis: .vertical)
                    .font(.subheadline)
                    .foregroundStyle(SpotmarkTheme.ink)
                    .lineLimit(3...8)
                    .formFieldBackground()
                    .accessibilityIdentifier("edit.note")
            }
            if !originalImportedNote.isEmpty && originalImportedNote != note {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Original Takeout note")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(SpotmarkTheme.secondaryInk)
                    Text(originalImportedNote)
                        .font(.footnote)
                        .foregroundStyle(SpotmarkTheme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(SpotmarkTheme.surfaceMuted.opacity(0.7))
                )
            }
        }
    }

    private func labeledField(
        _ label: String,
        text: Binding<String>,
        placeholder: String,
        keyboard: UIKeyboardType = .default,
        capitalization: TextInputAutocapitalization = .sentences,
        autocorrection: Bool = true,
        identifier: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            fieldLabel(label)
            TextField(placeholder, text: text)
                .font(.subheadline)
                .foregroundStyle(SpotmarkTheme.ink)
                .keyboardType(keyboard)
                .textInputAutocapitalization(capitalization)
                .autocorrectionDisabled(!autocorrection)
                .formFieldBackground()
                .accessibilityIdentifier(identifier)
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(SpotmarkTheme.secondaryInk)
    }

    private func toggleCategory(_ id: String) {
        if let index = selectedCategoryIds.firstIndex(of: id) {
            selectedCategoryIds.remove(at: index)
        } else {
            selectedCategoryIds.append(id)
        }
    }

    private func addNewList() {
        let raw = newListName.trimmed
        guard !raw.isEmpty else { return }
        let category = store.category(named: raw) ?? store.addCategory(named: raw)
        if let category, !selectedCategoryIds.contains(category.id) {
            selectedCategoryIds.append(category.id)
        }
        newListName = ""
        suggestionMessage = nil
    }

    private func parseNumber(_ raw: String) -> Double? {
        let text = raw.trimmed
        guard !text.isEmpty else { return nil }
        if let value = Double(text) { return value }
        if !text.contains("."), text.contains(",") {
            return Double(text.replacingOccurrences(of: ",", with: "."))
        }
        return nil
    }

    private func coordinatesFromFields() throws -> PlaceCoordinate? {
        let latRaw = latitudeText.trimmed
        let lngRaw = longitudeText.trimmed
        if latRaw.isEmpty && lngRaw.isEmpty { return nil }
        if lngRaw.isEmpty, let pair = PlaceCoordinate.parseLatLng(latRaw) {
            return pair
        }
        guard let lat = parseNumber(latRaw), let lng = parseNumber(lngRaw),
              PlaceCoordinate.isValid(latitude: lat, longitude: lng) else {
            throw StoreError.invalidCoordinates
        }
        return PlaceCoordinate(latitude: lat, longitude: lng)
    }

    private func save() {
        errorMessage = nil
        let cleanName = name.trimmed
        guard !cleanName.isEmpty else {
            errorMessage = StoreError.emptyName.errorDescription
            return
        }
        let coordinate: PlaceCoordinate?
        do {
            coordinate = try coordinatesFromFields()
        } catch {
            errorMessage = "Enter both latitude and longitude as decimal degrees, or leave both empty. Coordinates cannot be 0, 0."
            return
        }
        let cleanTags = Place.splitTags(tagsText)
        do {
            switch mode {
            case .add:
                let place = Place(
                    name: cleanName,
                    city: city.trimmed,
                    address: address.trimmed,
                    latitude: coordinate?.latitude,
                    longitude: coordinate?.longitude,
                    placeId: placeId.trimmed,
                    sourceURL: "",
                    note: note.trimmed,
                    importedNote: "",
                    tags: cleanTags,
                    categoryIds: selectedCategoryIds,
                    source: .manual,
                    needsReview: false
                )
                _ = try store.addManualPlace(place)
            case .edit(let original):
                var latest = store.place(id: original.id) ?? original
                latest.name = cleanName
                latest.city = city.trimmed
                latest.address = address.trimmed
                latest.latitude = coordinate?.latitude
                latest.longitude = coordinate?.longitude
                latest.placeId = placeId.trimmed
                latest.note = note
                latest.tags = cleanTags
                latest.categoryIds = selectedCategoryIds
                try store.updatePlace(latest)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func suggestCategories(config: SmartSuggestionConfig) {
        let cleanName = name.trimmed
        guard !cleanName.isEmpty else { return }
        isSuggesting = true
        suggestionMessage = nil
        suggestionIsError = false
        let prompt = SmartSuggestionPrompt(
            name: cleanName,
            city: city.trimmed,
            address: address.trimmed,
            tags: Place.splitTags(tagsText),
            note: note.trimmed
        )
        let existing = store.catalog.categories.map(\.name)
        Task {
            do {
                let suggestions = try await SmartSuggestions.suggest(prompt: prompt, existingLists: existing, config: config)
                await MainActor.run {
                    applySuggestions(suggestions)
                    isSuggesting = false
                }
            } catch {
                await MainActor.run {
                    isSuggesting = false
                    suggestionIsError = true
                    suggestionMessage = error.localizedDescription
                }
            }
        }
    }

    @MainActor
    private func applySuggestions(_ suggestions: [String]) {
        var added: [String] = []
        for suggestion in suggestions {
            if let existing = store.category(named: suggestion) {
                if !selectedCategoryIds.contains(existing.id) {
                    selectedCategoryIds.append(existing.id)
                    added.append(existing.name)
                }
            } else if let created = store.addCategory(named: suggestion) {
                if !selectedCategoryIds.contains(created.id) {
                    selectedCategoryIds.append(created.id)
                }
                added.append(created.name)
            }
        }
        suggestionIsError = false
        suggestionMessage = added.isEmpty
            ? "Those lists are already selected."
            : "Added: \(added.joined(separator: ", ")). Remove any chip above if you do not want it."
    }
}
