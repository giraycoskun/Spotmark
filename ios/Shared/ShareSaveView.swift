import SwiftUI

private struct ShareDraft: Equatable {
    var name: String = ""
    var city: String = ""
    var address: String = ""
    var note: String = ""
    var tagsText: String = ""
    var categoryIds: [String] = []
    var latitude: Double?
    var longitude: Double?
    var placeId: String = ""
    var featureId: String = ""
    var featureKey: String = ""
    var sourceURL: String = ""
    var needsReview: Bool = true
    var warning: String?
    var detailPills: [String] = []

    var coordinate: PlaceCoordinate? {
        guard let latitude, let longitude, PlaceCoordinate.isValid(latitude: latitude, longitude: longitude) else {
            return nil
        }
        return PlaceCoordinate(latitude: latitude, longitude: longitude)
    }
}

@MainActor
final class ShareInputModel: ObservableObject {
    @Published var inputText: String?

    init(inputText: String? = nil) {
        self.inputText = inputText
    }
}

struct IncomingShare: Identifiable {
    let id = UUID()
    let text: String
}

enum IncomingShareParser {
    /// Accepts a shared Maps URL, a `spotmark://share?url=…` link, or a
    /// `spotmark://share?text=…` link from LiveContainer, Shortcuts or other apps.
    static func text(from url: URL) -> String? {
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "spotmark" {
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            for name in ["url", "text"] {
                if let value = items.first(where: { $0.name.lowercased() == name })?.value?.trimmed,
                   !value.isEmpty {
                    return value
                }
            }
            return nil
        }
        if scheme == "http" || scheme == "https" {
            return url.absoluteString
        }
        return nil
    }

    static func text(fromPasted text: String?) -> String? {
        guard let value = text?.trimmed, !value.isEmpty else { return nil }
        return value
    }
}

struct ShareSaveView: View {
    @ObservedObject var model: ShareInputModel
    @ObservedObject var store: SpotmarkStore
    let onCancel: () -> Void
    let onSaved: () -> Void

    @State private var draft = ShareDraft()
    @State private var isLoading = true
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var nameFocused: Bool

    private var nameIsEmpty: Bool {
        draft.name.trimmed.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(SpotmarkTheme.hairline)
            if isLoading {
                loadingView
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if let warning = draft.warning, !warning.isEmpty {
                            warningBanner(warning)
                        }
                        if !draft.detailPills.isEmpty {
                            detailPills
                        }
                        nameSection
                        categorySection
                        optionalSection
                        if let errorMessage {
                            Text(errorMessage)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(SpotmarkTheme.danger)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 18)
                    .padding(.bottom, 20)
                }
                footer
            }
        }
        .background(SpotmarkTheme.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .task(id: model.inputText) {
            guard let input = model.inputText else { return }
            await prepareDraft(input: input)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(SpotmarkTheme.accentSoft)
                    .frame(width: 40, height: 40)
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(SpotmarkTheme.accent)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("Save to Spotmark")
                    .font(.title3.weight(.bold))
                    .fontDesign(.rounded)
                    .foregroundStyle(SpotmarkTheme.ink)
                Text("A local-first companion for Google Maps")
                    .font(.caption)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
            }
            Spacer()
            Button("Cancel", action: onCancel)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .accessibilityIdentifier("share.cancel")
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 14)
        .background(SpotmarkTheme.background)
    }

    private var loadingView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .tint(SpotmarkTheme.accent)
                .scaleEffect(1.15)
            Text(model.inputText == nil ? "Preparing the shared link…" : "Resolving this Google Maps link…")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(SpotmarkTheme.secondaryInk)
            Text(model.inputText == nil
                 ? "Spotmark is reading what you shared."
                 : "Public short links are expanded once to read the place.")
                .font(.caption)
                .foregroundStyle(SpotmarkTheme.tertiaryInk)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(30)
    }

    private func warningBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(SpotmarkTheme.warning)
            Text(message)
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

    private var detailPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(draft.detailPills, id: \.self) { pill in
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                        Text(pill)
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(SpotmarkTheme.teal)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(SpotmarkTheme.tealSoft))
                }
            }
        }
    }

    private var nameSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SpotmarkSectionLabel(text: "Place")
            TextField("Place name (required)", text: $draft.name)
                .font(.title3.weight(.semibold))
                .foregroundStyle(SpotmarkTheme.ink)
                .focused($nameFocused)
                .submitLabel(.done)
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(fieldBackground)
                .accessibilityIdentifier("share.name")
            if nameIsEmpty {
                Text("A name is required. Spotmark will not guess a place from an ambiguous link.")
                    .font(.caption)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
            }
        }
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 9) {
            SpotmarkSectionLabel(text: "Lists")
            if store.catalog.categories.isEmpty {
                Text("No lists yet. You can create one in Spotmark.")
                    .font(.caption)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.catalog.categories) { category in
                            Button {
                                toggleCategory(category.id)
                            } label: {
                                SpotmarkCategoryPill(category: category, selected: draft.categoryIds.contains(category.id))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 1)
                }
            }
        }
    }

    private var optionalSection: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 12) {
                TextField("City", text: $draft.city)
                    .textInputAutocapitalization(.words)
                    .padding(12)
                    .background(fieldBackground)
                    .accessibilityIdentifier("share.city")
                TextField("Tags, separated by commas", text: $draft.tagsText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(12)
                    .background(fieldBackground)
                    .accessibilityIdentifier("share.tags")
                TextField("Personal note", text: $draft.note, axis: .vertical)
                    .lineLimit(2...4)
                    .padding(12)
                    .background(fieldBackground)
                    .accessibilityIdentifier("share.note")
            }
            .padding(.top, 10)
        } label: {
            Text("Add city, tags or a note")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SpotmarkTheme.ink)
        }
        .tint(SpotmarkTheme.secondaryInk)
        .padding(14)
        .background(fieldBackground)
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Button {
                save()
            } label: {
                HStack(spacing: 8) {
                    if isSaving {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "bookmark.fill")
                    }
                    Text(isSaving ? "Saving…" : "Save place")
                }
            }
            .buttonStyle(SpotmarkPrimaryButtonStyle())
            .disabled(nameIsEmpty || isSaving)
            .opacity(nameIsEmpty || isSaving ? 0.45 : 1)
            .accessibilityIdentifier("share.save")
            Text("Saves locally on this device. Nothing is uploaded.")
                .font(.caption2)
                .foregroundStyle(SpotmarkTheme.tertiaryInk)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 14)
        .background(SpotmarkTheme.background)
    }

    private var fieldBackground: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(SpotmarkTheme.surface)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(SpotmarkTheme.hairline, lineWidth: 1)
            )
    }

    private func toggleCategory(_ id: String) {
        if let index = draft.categoryIds.firstIndex(of: id) {
            draft.categoryIds.remove(at: index)
        } else {
            draft.categoryIds.append(id)
        }
    }

    @MainActor
    private func prepareDraft(input: String) async {
        let parsed: ParsedPlaceLink
        if input.trimmed.isEmpty {
            parsed = .failure(kind: .notMaps, message: "Nothing shareable was found. Add a name to save a place manually.")
        } else {
            parsed = await MapsLinkResolver.resolve(text: input)
            // A newer input can arrive while an earlier resolve is in flight.
            if model.inputText != input { return }
        }
        apply(parsed)
        isLoading = false
        if nameIsEmpty { nameFocused = true }
    }

    private func apply(_ parsed: ParsedPlaceLink) {
        var value = ShareDraft()
        switch parsed.kind {
        case .place:
            value.name = parsed.name ?? ""
            value.city = parsed.city ?? ""
            value.address = parsed.address ?? ""
            value.latitude = parsed.latitude
            value.longitude = parsed.longitude
            value.placeId = parsed.placeId ?? ""
            value.featureId = parsed.featureId ?? ""
            value.featureKey = parsed.featureKey ?? ""
            value.sourceURL = parsed.sourceURL ?? ""
            value.needsReview = parsed.name == nil
            value.warning = parsed.message
            value.detailPills = detailPills(for: parsed)
        case .ambiguous, .error, .notMaps:
            value.name = parsed.name ?? ""
            value.sourceURL = parsed.kind == .notMaps ? "" : (parsed.sourceURL ?? "")
            value.needsReview = true
            value.warning = parsed.message ?? "This link does not identify one place. Review the details before saving."
            if let source = parsed.sourceURL, !source.isEmpty {
                value.detailPills = ["Link kept for reference"]
            }
        }
        // If the share sheet stored a place that is already in the library, default to its lists.
        if let existing = existingMatch(for: value) {
            value.categoryIds = existing.categoryIds
            value.city = value.city.isEmpty ? existing.city : value.city
            value.note = existing.note == existing.importedNote ? "" : existing.note
        }
        draft = value
    }

    private func detailPills(for parsed: ParsedPlaceLink) -> [String] {
        var pills: [String] = []
        if parsed.coordinate != nil { pills.append("Coordinates") }
        if let placeId = parsed.placeId, !placeId.isEmpty { pills.append("Place ID") }
        else if let featureId = parsed.featureId, !featureId.isEmpty { pills.append("Maps reference") }
        if parsed.name != nil { pills.append("Name") }
        return pills
    }

    private func existingMatch(for draft: ShareDraft) -> Place? {
        if !draft.placeId.isEmpty, let match = store.catalog.places.first(where: { $0.placeId == draft.placeId }) {
            return match
        }
        if !draft.featureKey.isEmpty, let match = store.catalog.places.first(where: { $0.featureKey == draft.featureKey }) {
            return match
        }
        if let coordinate = draft.coordinate {
            let name = TextNormalizer.phrase(draft.name)
            return store.catalog.places.first { place in
                TextNormalizer.phrase(place.name) == name && place.coordinate.map { $0.distanceMeters(to: coordinate) <= 30 } == true
            }
        }
        return nil
    }

    private func save() {
        errorMessage = nil
        let name = draft.name.trimmed
        guard !name.isEmpty else {
            errorMessage = StoreError.emptyName.errorDescription
            return
        }
        let entry = ImportedPlace(
            name: name,
            city: draft.city.trimmed,
            address: draft.address.trimmed,
            latitude: draft.coordinate?.latitude,
            longitude: draft.coordinate?.longitude,
            placeId: draft.placeId.trimmed,
            featureId: draft.featureId.trimmed,
            featureKey: draft.featureKey.trimmed,
            sourceURL: draft.sourceURL.trimmed,
            note: draft.note.trimmed,
            tags: Place.splitTags(draft.tagsText),
            categoryNames: [],
            source: .share,
            needsReview: draft.needsReview
        )
        isSaving = true
        do {
            _ = try store.saveSharedPlace(entry: entry, categoryIds: draft.categoryIds)
            onSaved()
        } catch {
            isSaving = false
            errorMessage = error.localizedDescription
        }
    }
}
