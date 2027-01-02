import XCTest
@testable import Spotmark

@MainActor
final class SpotmarkStoreTests: XCTestCase {
    private func fixtureRoot() -> URL {
        let bundle = Bundle(for: SpotmarkStoreTests.self)
        for name in ["TakeoutSamples", "takeout"] {
            if let url = bundle.url(forResource: name, withExtension: nil) {
                return url
            }
        }
        fatalError("Fixture folder missing from test bundle")
    }

    private func mainFiles() -> [ImportFile] {
        SampleLibrary.files(in: fixtureRoot(), includeEdgeCases: false)
    }

    private func tempCatalogURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("spotmark-tests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("catalog.json")
    }

    private func sampleEntry(
        name: String = "Cafe Test",
        placeId: String = "",
        featureKey: String = "",
        sourceURL: String = "https://www.google.com/maps/place/Cafe+Test",
        latitude: Double? = 38.71,
        longitude: Double? = -9.14,
        note: String = "",
        tags: [String] = [],
        categories: [String] = []
    ) -> ImportedPlace {
        ImportedPlace(
            name: name, city: "", address: "", latitude: latitude, longitude: longitude,
            placeId: placeId, featureId: "", featureKey: featureKey, sourceURL: sourceURL,
            note: note, tags: tags, categoryNames: categories, source: .takeoutCSV, needsReview: false
        )
    }

    func testImportPersistsCatalogAndMergesCategoriesTagsAndNotes() throws {
        let url = tempCatalogURL()
        let store = SpotmarkStore(fileURL: url, starterCategories: false)
        XCTAssertTrue(store.catalog.places.isEmpty)
        XCTAssertTrue(store.catalog.categories.isEmpty)

        let batch = TakeoutImporter.buildBatch(files: mainFiles())
        let summary = store.importBatch(batch)
        XCTAssertEqual(summary, ImportSummary(added: 8, merged: 0))
        XCTAssertEqual(store.catalog.places.count, 8)
        XCTAssertEqual(Set(store.catalog.categories.map(\.name)), ["Starred places", "Want to go"])

        let timeOut = try XCTUnwrap(store.catalog.places.first { $0.name == "Time Out Market Lisboa" })
        XCTAssertEqual(store.catalog.categories(for: timeOut).map(\.name).sorted(), ["Starred places", "Want to go"])
        XCTAssertEqual(Set(timeOut.tags), ["food", "market", "friends"])
        XCTAssertEqual(timeOut.importedNote, timeOut.note)
        XCTAssertTrue(timeOut.note.contains("Shared with Sam"))
        XCTAssertTrue(timeOut.note.contains("go hungry"))

        let reloaded = SpotmarkStore(fileURL: url, starterCategories: false)
        XCTAssertEqual(reloaded.catalog.places.count, 8)
        XCTAssertEqual(reloaded.catalog.categories.count, 2)
        let reloadedTimeOut = try XCTUnwrap(reloaded.catalog.places.first { $0.name == "Time Out Market Lisboa" })
        XCTAssertEqual(reloadedTimeOut.note, timeOut.note)
        XCTAssertEqual(reloadedTimeOut.categoryIds, timeOut.categoryIds)
    }

    func testReimportUpdatesWithoutDuplicatingOrRepeatingNotes() throws {
        let store = SpotmarkStore(fileURL: tempCatalogURL(), starterCategories: false)
        let batch = TakeoutImporter.buildBatch(files: mainFiles())
        XCTAssertEqual(store.importBatch(batch).added, 8)

        let before = try XCTUnwrap(store.catalog.places.first { $0.name == "Time Out Market Lisboa" })
        let impact = store.impact(of: batch)
        XCTAssertEqual(impact, ImportSummary(added: 0, merged: 8))
        let second = store.importBatch(batch)
        XCTAssertEqual(second, ImportSummary(added: 0, merged: 8))
        XCTAssertEqual(store.catalog.places.count, 8)

        let after = try XCTUnwrap(store.catalog.places.first { $0.name == "Time Out Market Lisboa" })
        XCTAssertEqual(after.note, before.note)
        XCTAssertEqual(after.importedNote, before.importedNote)
        XCTAssertEqual(after.categoryIds, before.categoryIds)
        XCTAssertEqual(after.id, before.id)
    }

    func testUserEditedNoteIsKeptWhenFutureImportsAddNotes() throws {
        let store = SpotmarkStore(fileURL: tempCatalogURL(), starterCategories: false)
        let batch = TakeoutImporter.buildBatch(files: mainFiles())
        _ = store.importBatch(batch)

        var timeOut = try XCTUnwrap(store.catalog.places.first { $0.name == "Time Out Market Lisboa" })
        let originalImported = timeOut.importedNote
        timeOut.note = "My own note about the market"
        try store.updatePlace(timeOut)

        _ = store.importBatch(batch)
        let updated = try XCTUnwrap(store.catalog.places.first { $0.name == "Time Out Market Lisboa" })
        XCTAssertTrue(updated.note.contains("My own note about the market"))
        XCTAssertEqual(updated.importedNote, originalImported)
        XCTAssertTrue(updated.noteWasEdited)
        XCTAssertEqual(updated.note.components(separatedBy: "My own note about the market").count - 1, 1)
    }

    func testManualPlaceValidationAndCategoryDeletion() throws {
        let store = SpotmarkStore(fileURL: tempCatalogURL(), starterCategories: false)
        let coffee = try XCTUnwrap(store.addCategory(named: "Coffee"))
        let category = store.category(named: "coffee")
        XCTAssertEqual(category?.id, coffee.id, "Category lookup must be case-insensitive")
        XCTAssertEqual(store.catalog.categories.count, 1)

        var manual = Place(
            name: "  Manual Cafe  ",
            city: "Lisboa",
            latitude: 38.7223,
            longitude: -9.1393,
            tags: ["#Coffee", "coffee", "morning"],
            categoryIds: [coffee.id],
            source: .manual
        )
        let saved = try store.addManualPlace(manual)
        XCTAssertEqual(saved.name, "Manual Cafe")
        XCTAssertEqual(saved.tags, ["Coffee", "morning"])
        XCTAssertEqual(store.catalog.places.count, 1)

        manual = saved
        manual.name = "   "
        XCTAssertThrowsError(try store.updatePlace(manual)) { error in
            XCTAssertEqual(error as? StoreError, .emptyName)
        }

        var invalid = saved
        invalid.latitude = 38.7
        invalid.longitude = nil
        XCTAssertThrowsError(try store.addManualPlace(invalid)) { error in
            XCTAssertEqual(error as? StoreError, .invalidCoordinates)
        }

        var reviewed = saved
        reviewed.needsReview = true
        reviewed.tags = ["morning", "morning"]
        try store.updatePlace(reviewed)
        let updated = try XCTUnwrap(store.place(id: saved.id))
        XCTAssertFalse(updated.needsReview)
        XCTAssertEqual(updated.tags, ["morning"])

        store.deleteCategory(id: coffee.id)
        XCTAssertTrue(store.catalog.categories.isEmpty)
        XCTAssertEqual(store.place(id: saved.id)?.categoryIds, [])
        XCTAssertEqual(store.catalog.places.count, 1, "Deleting a list must keep its places")
    }

    func testDeletePlaceAndResetRestoreStarterLists() throws {
        let store = SpotmarkStore(fileURL: tempCatalogURL(), starterCategories: false)
        let saved = try store.addManualPlace(Place(name: "Temporary", latitude: 41.0, longitude: 29.0))
        store.deletePlace(id: saved.id)
        XCTAssertTrue(store.catalog.places.isEmpty)

        store.resetAll()
        XCTAssertEqual(store.catalog.places.count, 0)
        XCTAssertEqual(store.catalog.categories.map(\.name), CategoryPalette.starter.map(\.name))
        XCTAssertEqual(Set(store.catalog.categories.map(\.colorHex)), Set(CategoryPalette.starter.map(\.colorHex)))
    }

    func testSharedPlaceSaveAddsThenMergesByPlaceID() throws {
        let store = SpotmarkStore(fileURL: tempCatalogURL(), starterCategories: true)
        let trip = try XCTUnwrap(store.addCategory(named: "Trip"))
        let first = sampleEntry(
            name: "Museum One",
            placeId: "ChIJN1t_tDeuEmsRUsoyG83frY4",
            note: "See the roof",
            tags: ["art"],
            categories: []
        )
        XCTAssertEqual(try store.saveSharedPlace(entry: first, categoryIds: [trip.id]), .added)

        let second = sampleEntry(
            name: "Museum One",
            placeId: "ChIJN1t_tDeuEmsRUsoyG83frY4",
            note: "Closed on Mondays",
            tags: ["art", "rainy day"],
            categories: []
        )
        XCTAssertEqual(try store.saveSharedPlace(entry: second, categoryIds: [trip.id]), .merged)
        XCTAssertEqual(store.catalog.places.count, 1)
        let merged = try XCTUnwrap(store.catalog.places.first)
        XCTAssertEqual(Set(merged.tags), ["art", "rainy day"])
        XCTAssertTrue(merged.note.contains("See the roof"))
        XCTAssertTrue(merged.note.contains("Closed on Mondays"))
        XCTAssertEqual(merged.categoryIds, [trip.id])

        var nameless = second
        nameless.name = "   "
        XCTAssertThrowsError(try store.saveSharedPlace(entry: nameless, categoryIds: [])) { error in
            XCTAssertEqual(error as? StoreError, .emptyName)
        }
    }

    func testAmbiguousShareCanBeSavedNeedsReviewAndClearedByEdit() throws {
        let store = SpotmarkStore(fileURL: tempCatalogURL(), starterCategories: false)
        let ambiguous = sampleEntry(name: "Needs a home", placeId: "", featureKey: "", sourceURL: "https://maps.app.goo.gl/abc", latitude: nil, longitude: nil)
        var entry = ambiguous
        entry.needsReview = true
        XCTAssertEqual(try store.saveSharedPlace(entry: entry, categoryIds: []), .added)
        let saved = try XCTUnwrap(store.catalog.places.first)
        XCTAssertTrue(saved.needsReview)
        XCTAssertFalse(saved.hasCoordinates)
        XCTAssertNil(saved.city.isEmpty ? nil : saved.city)

        var fixed = saved
        fixed.name = "Actual Place"
        fixed.city = "Lisboa"
        fixed.latitude = 38.7
        fixed.longitude = -9.14
        fixed.placeId = "ChIJN1t_tDeuEmsRUsoyG83frY4"
        try store.updatePlace(fixed)
        let updated = try XCTUnwrap(store.place(id: saved.id))
        XCTAssertFalse(updated.needsReview)
        XCTAssertEqual(updated.city, "Lisboa")
        XCTAssertEqual(updated.placeId, "ChIJN1t_tDeuEmsRUsoyG83frY4")
        XCTAssertTrue(updated.needsReview == false)
    }

    func testPlaceDisplayLocationFallsBackToCoordinates() {
        let coordinatesOnly = Place(name: "Coordinates only", latitude: 38.911418, longitude: -77.046695)
        XCTAssertEqual(coordinatesOnly.displayLocation, "38.9114, -77.0467")

        let addressed = Place(name: "Addressed", city: "Lisboa", address: "Calçada da Ajuda", latitude: 38.7, longitude: -9.2)
        XCTAssertEqual(addressed.displayLocation, "Lisboa · Calçada da Ajuda")

        let none = Place(name: "No location")
        XCTAssertEqual(none.displayLocation, "")
    }

    func testStarterCategoriesAndDeterministicPalette() {
        let store = SpotmarkStore(fileURL: tempCatalogURL(), starterCategories: true)
        XCTAssertEqual(store.catalog.categories.map(\.name), ["Want to go", "Favorites", "Food & drink", "Outdoors"])
        XCTAssertEqual(
            CategoryPalette.colorHex(forName: "Food & Drink"),
            CategoryPalette.colorHex(forName: "food & drink")
        )
        XCTAssertEqual(
            CategoryPalette.colorHex(forName: "Belém"),
            CategoryPalette.colorHex(forName: "BELEM")
        )
        XCTAssertTrue(CategoryPalette.colors.contains(CategoryPalette.colorHex(forName: "Anything New")))
    }
}
