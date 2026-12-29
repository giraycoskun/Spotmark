import Foundation
import Combine

struct ImportSummary: Equatable, Sendable {
    var added: Int
    var merged: Int
}

enum ShareSaveOutcome: Equatable, Sendable {
    case added
    case merged
}

enum StoreError: LocalizedError, Equatable {
    case emptyName
    case invalidCoordinates
    case missingPlace

    var errorDescription: String? {
        switch self {
        case .emptyName: return "Add a place name before saving."
        case .invalidCoordinates: return "Enter both latitude and longitude, or leave both empty."
        case .missingPlace: return "That place is no longer in the library."
        }
    }
}

@MainActor
final class SpotmarkStore: ObservableObject {
    static let appGroupIdentifier = "group.dev.giraycoskun.spotmark"
    static let catalogFileName = "spotmark-catalog.json"
    static let shared = SpotmarkStore()

    @Published private(set) var catalog: Catalog
    @Published var lastError: String?

    let fileURL: URL
    private let seedStarterCategories: Bool

    init(fileURL: URL? = nil, starterCategories: Bool = true) {
        self.seedStarterCategories = starterCategories
        self.fileURL = fileURL ?? SpotmarkStore.defaultFileURL()
        self.catalog = Catalog()
        load(createIfMissing: true)
    }

    /// The app and the share extension both read this file from the App Group container.
    static func defaultFileURL() -> URL {
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) {
            return container.appendingPathComponent(catalogFileName)
        }
        return fallbackFileURL()
    }

    static func fallbackFileURL() -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return support.appendingPathComponent("Spotmark", isDirectory: true).appendingPathComponent(catalogFileName)
    }

    static func usingSharedContainer() -> Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) != nil
    }

    func reload() {
        load(createIfMissing: false)
    }

    // MARK: Persistence

    private func load(createIfMissing: Bool) {
        let fileManager = FileManager.default
        if let data = try? Data(contentsOf: fileURL), !data.isEmpty {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            do {
                let decoded = try decoder.decode(Catalog.self, from: data)
                catalog = sanitize(decoded)
                return
            } catch {
                let backup = fileURL.deletingLastPathComponent()
                    .appendingPathComponent("spotmark-catalog.corrupt-\(Int(Date().timeIntervalSince1970)).json")
                try? fileManager.moveItem(at: fileURL, to: backup)
                lastError = "The saved catalog could not be read and was backed up before starting fresh."
            }
        }
        guard createIfMissing else {
            if catalog.places.isEmpty && catalog.categories.isEmpty {
                catalog = Catalog(categories: seedStarterCategories ? CategoryPalette.makeStarterCategories() : [])
            }
            return
        }
        catalog = Catalog(categories: seedStarterCategories ? CategoryPalette.makeStarterCategories() : [])
        persist()
    }

    private func sanitize(_ decoded: Catalog) -> Catalog {
        var value = decoded
        var seenCategoryNames = Set<String>()
        value.categories = value.categories.filter { category in
            let key = TextNormalizer.fold(category.name)
            guard !key.isEmpty, seenCategoryNames.insert(key).inserted else { return false }
            return true
        }
        let categoryIds = Set(value.categories.map(\.id))
        for index in value.places.indices {
            value.places[index].tags = Place.uniqueTags(value.places[index].tags)
            value.places[index].categoryIds = value.places[index].categoryIds.filter { categoryIds.contains($0) }
            if value.places[index].importedNote.isEmpty && !value.places[index].note.isEmpty && value.places[index].source != .manual && value.places[index].source != .share {
                value.places[index].importedNote = value.places[index].note
            }
        }
        return value
    }

    private func persist() {
        do {
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(catalog)
            try data.write(to: fileURL, options: [.atomic])
            lastError = nil
        } catch {
            lastError = "Could not save Spotmark data: \(error.localizedDescription)"
        }
    }

    // MARK: Lookups

    func place(id: String) -> Place? {
        catalog.places.first { $0.id == id }
    }

    func category(named name: String) -> Category? {
        let key = TextNormalizer.fold(name)
        return catalog.categories.first { TextNormalizer.fold($0.name) == key }
    }

    @discardableResult
    func ensureCategory(named rawName: String, colorHex: String? = nil, now: Date = Date()) -> Category? {
        let name = rawName.trimmed
        guard !name.isEmpty else { return nil }
        if let existing = category(named: name) { return existing }
        let category = Category(
            id: UUID().uuidString,
            name: name,
            colorHex: colorHex ?? CategoryPalette.colorHex(forName: name),
            createdAt: now
        )
        catalog.categories.append(category)
        return category
    }

    // MARK: Duplicate matching and merging

    private func sourceKey(_ raw: String) -> String {
        var value = raw.trimmed.lowercased()
        while value.hasSuffix("/") { value.removeLast() }
        return value
    }

    private func duplicateIndex(for incoming: ImportedPlace) -> Int? {
        if !incoming.placeId.isEmpty,
           let index = catalog.places.firstIndex(where: { $0.placeId == incoming.placeId }) {
            return index
        }
        if !incoming.featureKey.isEmpty,
           let index = catalog.places.firstIndex(where: { $0.featureKey == incoming.featureKey }) {
            return index
        }
        let incomingKey = sourceKey(incoming.sourceURL)
        if !incomingKey.isEmpty,
           let index = catalog.places.firstIndex(where: { sourceKey($0.sourceURL) == incomingKey }) {
            return index
        }
        let incomingName = incoming.normalizedName
        if !incomingName.isEmpty, let incomingCoordinate = incoming.coordinate {
            if let index = catalog.places.firstIndex(where: { place in
                TextNormalizer.phrase(place.name) == incomingName
                    && place.coordinate.map { $0.distanceMeters(to: incomingCoordinate) <= 30 } == true
            }) {
                return index
            }
        }
        // Name-only rows (no URL, IDs or coordinates) still merge with an identical name-only place.
        if !incomingName.isEmpty, incoming.coordinate == nil, incoming.placeId.isEmpty, incoming.featureKey.isEmpty, incomingKey.isEmpty {
            if let index = catalog.places.firstIndex(where: { place in
                TextNormalizer.phrase(place.name) == incomingName
                    && place.coordinate == nil
                    && place.placeId.isEmpty
                    && place.featureKey.isEmpty
                    && sourceKey(place.sourceURL).isEmpty
            }) {
                return index
            }
        }
        return nil
    }

    private func makePlace(from incoming: ImportedPlace, categoryIds: [String], now: Date) -> Place {
        let note = incoming.note.trimmed
        return Place(
            id: UUID().uuidString,
            name: incoming.name.trimmed,
            city: incoming.city.trimmed,
            address: incoming.address.trimmed,
            latitude: incoming.coordinate?.latitude,
            longitude: incoming.coordinate?.longitude,
            placeId: incoming.placeId.trimmed,
            featureId: incoming.featureId.trimmed,
            featureKey: incoming.featureKey.trimmed,
            sourceURL: incoming.sourceURL.trimmed,
            note: note,
            importedNote: note,
            tags: Place.uniqueTags(incoming.tags),
            categoryIds: categoryIds,
            createdAt: now,
            updatedAt: now,
            source: incoming.source,
            needsReview: incoming.needsReview
        )
    }

    private func merge(existing: Place, with incoming: ImportedPlace, categoryIds: [String], now: Date) -> Place {
        var merged = existing
        if merged.name.trimmed.isEmpty { merged.name = incoming.name.trimmed }
        if merged.city.trimmed.isEmpty { merged.city = incoming.city.trimmed }
        if merged.address.trimmed.isEmpty { merged.address = incoming.address.trimmed }
        if !merged.hasCoordinates, let coordinate = incoming.coordinate {
            merged.latitude = coordinate.latitude
            merged.longitude = coordinate.longitude
        }
        if merged.placeId.trimmed.isEmpty { merged.placeId = incoming.placeId.trimmed }
        if merged.featureId.trimmed.isEmpty { merged.featureId = incoming.featureId.trimmed }
        if merged.featureKey.trimmed.isEmpty { merged.featureKey = incoming.featureKey.trimmed }
        if merged.sourceURL.trimmed.isEmpty { merged.sourceURL = incoming.sourceURL.trimmed }

        let incomingNote = incoming.note.trimmed
        if !incomingNote.isEmpty {
            let wasEdited = merged.noteWasEdited
            let combinedImported = ImportedPlace.appendNote(merged.importedNote, incomingNote)
            merged.importedNote = combinedImported
            if wasEdited {
                merged.note = ImportedPlace.appendNote(merged.note, incomingNote)
            } else {
                merged.note = combinedImported
            }
        }
        merged.tags = Place.uniqueTags(merged.tags + incoming.tags)
        var ids = merged.categoryIds
        let validIncoming = categoryIds.filter { catalog.category(for: $0) != nil }
        for id in validIncoming where !ids.contains(id) { ids.append(id) }
        merged.categoryIds = ids
        merged.needsReview = merged.needsReview && incoming.needsReview
        merged.updatedAt = now
        return merged
    }

    // MARK: Import

    func impact(of batch: ImportBatch) -> ImportSummary {
        var added = 0
        var merged = 0
        for entry in batch.places {
            if duplicateIndex(for: entry) != nil {
                merged += 1
            } else {
                added += 1
            }
        }
        return ImportSummary(added: added, merged: merged)
    }

    @discardableResult
    func importBatch(_ batch: ImportBatch, now: Date = Date()) -> ImportSummary {
        var summary = ImportSummary(added: 0, merged: 0)
        for entry in batch.places {
            let categoryIds = ImportedPlace.uniqueNames(entry.categoryNames).compactMap { name in
                ensureCategory(named: name, colorHex: nil, now: now)?.id
            }
            if let index = duplicateIndex(for: entry) {
                catalog.places[index] = merge(existing: catalog.places[index], with: entry, categoryIds: categoryIds, now: now)
                summary.merged += 1
            } else {
                catalog.places.append(makePlace(from: entry, categoryIds: categoryIds, now: now))
                summary.added += 1
            }
        }
        persist()
        return summary
    }

    // MARK: Sharing and manual editing

    @discardableResult
    func saveSharedPlace(
        entry: ImportedPlace,
        categoryIds: [String],
        now: Date = Date()
    ) throws -> ShareSaveOutcome {
        let name = entry.name.trimmed
        guard !name.isEmpty else { throw StoreError.emptyName }
        var cleaned = entry
        cleaned.name = name
        let validCategoryIds = categoryIds.filter { catalog.category(for: $0) != nil }

        if let index = duplicateIndex(for: cleaned) {
            catalog.places[index] = merge(existing: catalog.places[index], with: cleaned, categoryIds: validCategoryIds, now: now)
            persist()
            return .merged
        }
        let place = makePlace(from: cleaned, categoryIds: validCategoryIds, now: now)
        catalog.places.append(place)
        persist()
        return .added
    }

    @discardableResult
    func addManualPlace(_ place: Place) throws -> Place {
        var cleaned = place
        cleaned.name = place.name.trimmed
        guard !cleaned.name.isEmpty else { throw StoreError.emptyName }
        if (cleaned.latitude == nil) != (cleaned.longitude == nil) { throw StoreError.invalidCoordinates }
        cleaned.tags = Place.uniqueTags(place.tags)
        cleaned.categoryIds = place.categoryIds.filter { catalog.category(for: $0) != nil }
        cleaned.updatedAt = Date()
        cleaned.needsReview = false
        if cleaned.id.isEmpty { cleaned.id = UUID().uuidString }
        catalog.places.append(cleaned)
        persist()
        return cleaned
    }

    func updatePlace(_ place: Place) throws {
        guard let index = catalog.places.firstIndex(where: { $0.id == place.id }) else { throw StoreError.missingPlace }
        var cleaned = place
        cleaned.name = place.name.trimmed
        guard !cleaned.name.isEmpty else { throw StoreError.emptyName }
        if (cleaned.latitude == nil) != (cleaned.longitude == nil) { throw StoreError.invalidCoordinates }
        cleaned.tags = Place.uniqueTags(place.tags)
        cleaned.categoryIds = place.categoryIds.filter { catalog.category(for: $0) != nil }
        cleaned.updatedAt = Date()
        cleaned.needsReview = false
        catalog.places[index] = cleaned
        persist()
    }

    func deletePlace(id: String) {
        catalog.places.removeAll { $0.id == id }
        persist()
    }

    // MARK: Categories and reset

    @discardableResult
    func addCategory(named rawName: String, colorHex: String? = nil) -> Category? {
        let now = Date()
        let category = ensureCategory(named: rawName, colorHex: colorHex, now: now)
        persist()
        return category
    }

    func updateCategory(_ category: Category) {
        guard let index = catalog.categories.firstIndex(where: { $0.id == category.id }) else { return }
        let name = category.name.trimmed
        guard !name.isEmpty else { return }
        // Keep category names unique so imports always merge into the same list.
        if catalog.categories.contains(where: { $0.id != category.id && TextNormalizer.fold($0.name) == TextNormalizer.fold(name) }) {
            return
        }
        var updated = category
        updated.name = name
        catalog.categories[index] = updated
        persist()
    }

    func deleteCategory(id: String) {
        catalog.categories.removeAll { $0.id == id }
        for index in catalog.places.indices {
            catalog.places[index].categoryIds.removeAll { $0 == id }
        }
        persist()
    }

    func resetAll() {
        catalog = Catalog(categories: CategoryPalette.makeStarterCategories())
        persist()
    }
}
