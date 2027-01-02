import XCTest
@testable import Spotmark

final class TakeoutImporterTests: XCTestCase {
    private func fixtureRoot() -> URL {
        let bundle = Bundle(for: TakeoutImporterTests.self)
        for name in ["TakeoutSamples", "takeout"] {
            if let url = bundle.url(forResource: name, withExtension: nil) {
                return url
            }
        }
        if let resource = bundle.resourceURL,
           let enumerator = FileManager.default.enumerator(at: resource, includingPropertiesForKeys: [.isDirectoryKey]) {
            for case let url as URL in enumerator {
                if url.lastPathComponent == "Saved", url.hasDirectoryPath {
                    return url.deletingLastPathComponent()
                }
            }
        }
        fatalError("Fixture folder missing from test bundle")
    }

    private func files(includeEdgeCases: Bool) -> [ImportFile] {
        SampleLibrary.files(in: fixtureRoot(), includeEdgeCases: includeEdgeCases)
    }

    func testMainSampleBatchCollapsesTwelveRowsIntoEightPlaces() {
        let input = files(includeEdgeCases: false)
        XCTAssertEqual(input.map(\.name).sorted(), ["Saved Places.json", "Starred places.csv", "Want to go.csv"])

        let batch = TakeoutImporter.buildBatch(files: input)
        XCTAssertEqual(batch.rawRows, 12)
        XCTAssertEqual(batch.places.count, 8)
        XCTAssertEqual(batch.mergedInBatch, 4)
        XCTAssertEqual(batch.skippedRows, 0)
        XCTAssertTrue(batch.issues.isEmpty, "Unexpected issues: \(batch.issues)")
        XCTAssertEqual(Set(batch.categoryNames), ["Starred places", "Want to go"])

        let byName = Dictionary(uniqueKeysWithValues: batch.places.map { ($0.name, $0) })
        XCTAssertEqual(Set(byName.keys), [
            "Jardim Botânico da Ajuda", "Miradouro da Senhora do Monte", "Time Out Market Lisboa",
            "Pastéis de Belém", "Dropped pin near Alfama", "No URL place",
            "Museu Nacional do Azulejo", "Mystery stop"
        ])

        let timeOut = try! XCTUnwrap(byName["Time Out Market Lisboa"])
        XCTAssertEqual(Set(timeOut.categoryNames), ["Starred places", "Want to go"])
        XCTAssertEqual(Set(timeOut.tags), ["food", "market", "friends"])
        XCTAssertEqual(timeOut.coordinate?.latitude ?? 0, 38.70692, accuracy: 0.00001)
        XCTAssertEqual(timeOut.coordinate?.longitude ?? 0, -9.14585, accuracy: 0.00001)
        XCTAssertEqual(timeOut.featureKey, "4f3b2a9c8d7e6f50")
        XCTAssertTrue(timeOut.note.contains("go hungry"))
        XCTAssertTrue(timeOut.note.contains("Order the pastel de nata first"))
        XCTAssertTrue(timeOut.note.contains("Shared with Sam"))
        XCTAssertTrue(timeOut.note.contains("Meet friends at the main hall"))

        let jardin = try! XCTUnwrap(byName["Jardim Botânico da Ajuda"])
        XCTAssertEqual(jardin.city, "Lisboa")
        XCTAssertTrue(jardin.address.contains("Calçada da Ajuda"))
        XCTAssertEqual(jardin.coordinate?.latitude ?? 0, 38.70548, accuracy: 0.00001)
        XCTAssertTrue(jardin.note.contains("free entry on Sundays"))
        XCTAssertTrue(jardin.note.contains("Quiet garden for a slow morning"))
        XCTAssertTrue(jardin.note.contains("Quiet on weekdays"))
        XCTAssertEqual(Set(jardin.categoryNames), ["Starred places"])

        let droppedPin = try! XCTUnwrap(byName["Dropped pin near Alfama"])
        XCTAssertEqual(Set(droppedPin.categoryNames), ["Starred places", "Want to go"])
        XCTAssertEqual(droppedPin.coordinate?.latitude ?? 0, 38.7115, accuracy: 0.0001)
        XCTAssertEqual(droppedPin.coordinate?.longitude ?? 0, -9.1290, accuracy: 0.0001)
        XCTAssertTrue(droppedPin.note.contains("Coordinates were zeroed in Takeout"))
        XCTAssertTrue(droppedPin.note.contains("Meeting point for the walking loop"))

        let museum = try! XCTUnwrap(byName["Museu Nacional do Azulejo"])
        XCTAssertEqual(museum.coordinate?.latitude ?? 0, 38.7246, accuracy: 0.0001)
        XCTAssertEqual(museum.coordinate?.longitude ?? 0, -9.1149, accuracy: 0.0001)
        XCTAssertEqual(museum.featureKey, "5f6e7d8c9b0a1b2c")
        XCTAssertEqual(museum.categoryNames, ["Starred places"])

        let pasteis = try! XCTUnwrap(byName["Pastéis de Belém"])
        XCTAssertEqual(pasteis.note, "Warm custard tart, cinnamon on top")
        XCTAssertEqual(Set(pasteis.tags), ["food", "classic"])
        XCTAssertEqual(pasteis.coordinate?.latitude ?? 0, 38.6975, accuracy: 0.0001)

        let mystery = try! XCTUnwrap(byName["Mystery stop"])
        XCTAssertEqual(mystery.city, "Faro")
        XCTAssertEqual(mystery.coordinate?.latitude ?? 0, 37.0190, accuracy: 0.0001)
        XCTAssertTrue(mystery.sourceURL.isEmpty)
        XCTAssertTrue(mystery.placeId.isEmpty)
        XCTAssertEqual(mystery.source, .takeoutJSON)

        let noURL = try! XCTUnwrap(byName["No URL place"])
        XCTAssertNil(noURL.coordinate)
        XCTAssertTrue(noURL.sourceURL.isEmpty)
        XCTAssertEqual(noURL.categoryNames, ["Want to go"])
        XCTAssertEqual(noURL.source, .takeoutCSV)
        XCTAssertFalse(noURL.needsReview)
    }

    func testLocalizedFiveColumnCSVParsesTurkishHeadersAndNotes() {
        let file = files(includeEdgeCases: true).first { $0.name == "İstanbul Trip.csv" }!
        let result = TakeoutImporter.parseFile(name: file.name, data: file.data)
        XCTAssertEqual(result.rawRows, 3)
        XCTAssertEqual(result.skippedRows, 0)
        XCTAssertTrue(result.issues.isEmpty, "\(result.issues)")
        XCTAssertEqual(result.places.count, 3)

        let byName = Dictionary(uniqueKeysWithValues: result.places.map { ($0.name, $0) })
        let galata = byName["Galata Kulesi"]!
        XCTAssertEqual(galata.note, "Gün batımında git\nİlk kez 2024")
        XCTAssertEqual(galata.tags, ["kule", "manzara"])
        XCTAssertEqual(galata.categoryNames, ["İstanbul Trip"])
        XCTAssertEqual(galata.coordinate?.latitude ?? 0, 41.02564, accuracy: 0.00001)
        XCTAssertEqual(galata.coordinate?.longitude ?? 0, 28.97415, accuracy: 0.00001)
        XCTAssertEqual(galata.featureKey, "2d3c4b5a69788796")
        XCTAssertEqual(galata.source, .takeoutCSV)

        let suleymaniye = byName["Süleymaniye Camii"]!
        XCTAssertEqual(suleymaniye.tags, ["cami"])
        XCTAssertTrue(suleymaniye.note.isEmpty)
        XCTAssertEqual(suleymaniye.coordinate?.latitude ?? 0, 41.0054, accuracy: 0.0001)
        XCTAssertEqual(suleymaniye.featureKey, "3f4e5d6c7b8a9990")
        XCTAssertFalse(suleymaniye.needsReview)

        let kapalicarsi = byName["Kapalıçarşı"]!
        XCTAssertEqual(kapalicarsi.tags, ["çarşı", "hediye"])
        XCTAssertEqual(kapalicarsi.featureKey, "4a5b6c7d8e9f0011")
    }

    func testAmbiguousLinksAreFlaggedWithoutGuessingDetails() {
        let file = files(includeEdgeCases: true).first { $0.name == "Ambiguous links.csv" }!
        let result = TakeoutImporter.parseFile(name: file.name, data: file.data)
        XCTAssertEqual(result.places.count, 3)
        XCTAssertEqual(result.rawRows, 3)
        let byName = Dictionary(uniqueKeysWithValues: result.places.map { ($0.name, $0) })

        let acropolis = byName["Single place query with Place ID"]!
        XCTAssertEqual(acropolis.placeId, "ChIJN1t_tDeuEmsRUsoyG83frY4")
        XCTAssertNil(acropolis.coordinate)
        XCTAssertEqual(acropolis.address, "Athens, Greece")
        XCTAssertFalse(acropolis.needsReview)
        XCTAssertEqual(acropolis.tags, [])

        for name in ["Ambiguous coffee search", "Saved list link"] {
            let entry = byName[name]!
            XCTAssertNil(entry.coordinate, name)
            XCTAssertTrue(entry.placeId.isEmpty, name)
            XCTAssertTrue(entry.featureKey.isEmpty, name)
            XCTAssertTrue(entry.needsReview, name)
            XCTAssertFalse(entry.sourceURL.isEmpty, name)
        }
        XCTAssertEqual(result.issues.count, 2)
        XCTAssertTrue(result.issues.allSatisfy { $0.contains("does not identify one place") })
    }

    func testTakeoutCSVRecoversCoordinatesFromFeatureIDWithoutAddressOrPinCoordinates() {
        let csv = """
        Title,Note,URL,Tags,Comment
        "The Phillips Collection","",https://google.com/maps/place/The+Phillips+Collection/data=!4m2!3m1!1s0x89b7b7c8c18d1011:0x5ebf642c05a560f7,,
        "National Building Museum","",https://google.com/maps/place/National+Building+Museum/data=!4m2!3m1!1s0x89b7b78ee8345b73:0x48233bd191725f45,,
        "Bad feature","",https://google.com/maps/place/Bad+feature/data=!4m2!3m1!1s0x0:0x0,,
        """
        let result = TakeoutImporter.parseFile(name: "Washington.csv", data: Data(csv.utf8))
        XCTAssertEqual(result.places.count, 3)
        XCTAssertTrue(result.issues.isEmpty, "\(result.issues)")

        let phillips = result.places[0]
        XCTAssertEqual(phillips.name, "The Phillips Collection")
        XCTAssertEqual(phillips.featureId, "0x89b7b7c8c18d1011:0x5ebf642c05a560f7")
        XCTAssertEqual(phillips.featureKey, "5ebf642c05a560f7")
        XCTAssertEqual(phillips.coordinate?.latitude ?? 0, 38.911418, accuracy: 0.0002)
        XCTAssertEqual(phillips.coordinate?.longitude ?? 0, -77.046695, accuracy: 0.0002)
        XCTAssertFalse(phillips.needsReview)

        let building = result.places[1]
        XCTAssertEqual(building.name, "National Building Museum")
        XCTAssertEqual(building.coordinate?.latitude ?? 0, 38.897296, accuracy: 0.0002)
        XCTAssertEqual(building.coordinate?.longitude ?? 0, -77.017658, accuracy: 0.0002)

        XCTAssertNil(result.places[2].coordinate)
    }

    func testGeoJSONRecoversZeroCoordinatesFromFeatureIDURL() {
        let json = """
        {"type":"FeatureCollection","features":[
          {"type":"Feature","geometry":{"type":"Point","coordinates":[0,0]},"properties":{"google_maps_url":"https://www.google.com/maps/place/National+Building+Museum/data=!4m2!3m1!1s0x89b7b78ee8345b73:0x48233bd191725f45","location":{"name":"National Building Museum","address":"401 F St NW, Washington, DC"}}}
        ]}
        """
        let result = TakeoutImporter.parseFile(name: "Saved Places.json", data: Data(json.utf8))
        XCTAssertEqual(result.places.count, 1)
        let place = result.places[0]
        XCTAssertEqual(place.name, "National Building Museum")
        XCTAssertEqual(place.address, "401 F St NW, Washington, DC")
        XCTAssertEqual(place.featureId, "0x89b7b78ee8345b73:0x48233bd191725f45")
        XCTAssertEqual(place.coordinate?.latitude ?? 0, 38.897296, accuracy: 0.0002)
        XCTAssertEqual(place.coordinate?.longitude ?? 0, -77.017658, accuracy: 0.0002)
    }

    func testS2CellDecodingRejectsInvalidFeatureIDs() {
        XCTAssertNil(S2CellCoordinate.coordinate(fromFeatureId: ""))
        XCTAssertNil(S2CellCoordinate.coordinate(fromFeatureId: "not-hex:0x1"))
        XCTAssertNil(S2CellCoordinate.coordinate(fromCellId: 0))
    }

    func testGenericJSONArrayIsSupported() {
        let json = """
        [
          {"name":"Alpha Cafe","lat":41.01,"lng":28.97,"list":"Coffee","note":"Try the flat white","tags":["morning"],"placeId":"ChIJalpha123"},
          {"name":"Beta Park","latitude":48.85,"longitude":2.35,"lists":["Parks","Summer"],"url":"https://www.google.com/maps/search/48.85,2.35"}
        ]
        """
        let result = TakeoutImporter.parseFile(name: "custom.json", data: Data(json.utf8))
        XCTAssertTrue(result.issues.isEmpty, "\(result.issues)")
        XCTAssertEqual(result.places.count, 2)
        let alpha = result.places[0]
        XCTAssertEqual(alpha.categoryNames, ["Coffee"])
        XCTAssertEqual(alpha.tags, ["morning"])
        XCTAssertEqual(alpha.placeId, "ChIJalpha123")
        XCTAssertEqual(alpha.latitude ?? 0, 41.01, accuracy: 0.0001)
        XCTAssertEqual(alpha.source, .takeoutJSON)
        let beta = result.places[1]
        XCTAssertEqual(beta.categoryNames, ["Parks", "Summer"])
        XCTAssertEqual(beta.tags, [])
        XCTAssertEqual(beta.latitude ?? 0, 48.85, accuracy: 0.0001)
        XCTAssertFalse(beta.needsReview)
    }

    func testMalformedAndEmptyFilesReturnIssuesInsteadOfCrashing() {
        let empty = TakeoutImporter.parseFile(name: "empty.csv", data: Data())
        XCTAssertEqual(empty.places.count, 0)
        XCTAssertTrue(empty.issues[0].contains("empty"))

        let malformed = TakeoutImporter.parseFile(name: "broken.json", data: Data("{not json".utf8))
        XCTAssertEqual(malformed.places.count, 0)
        XCTAssertTrue(malformed.issues[0].contains("could not be parsed"))

        let noURL = TakeoutImporter.parseFile(name: "places.csv", data: Data("Title,Note\nAlpha,hello\n".utf8))
        XCTAssertEqual(noURL.places.count, 0)
        XCTAssertTrue(noURL.issues[0].contains("No URL") || noURL.issues[0].contains("no URL"))

        let unsupported = TakeoutImporter.parseFile(name: "data.json", data: Data("{\"hello\":\"world\"}".utf8))
        XCTAssertEqual(unsupported.places.count, 0)
        XCTAssertTrue(unsupported.issues[0].contains("unsupported JSON"))
    }

    func testCSVParserHandlesQuotesCommasAndNewlines() {
        let rows = CSV.parse("Title,Note,URL\r\n\"Place, with comma\",\"Line one\nLine two\",https://example.com/a\r\nLast,,https://example.com/b")
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows[1], ["Place, with comma", "Line one\nLine two", "https://example.com/a"])
        XCTAssertEqual(rows[2], ["Last", "", "https://example.com/b"])
    }

    func testImportFileLoadReadsPickedURLsAndCountsUnreadableFiles() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("spotmark-import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let csv = "Başlık,Not,URL,Etiketler,Yorum\n\"Galata Kulesi\",\"Gün batımında git\",https://www.google.com/maps/place/Galata+Kulesi/@41.0256,28.9741,17z,kule,\n"
        let json = #"{"type":"FeatureCollection","features":[]}"#
        let csvURL = directory.appendingPathComponent("İstanbul Trip.csv")
        let jsonURL = directory.appendingPathComponent("Saved Places.json")
        try Data(csv.utf8).write(to: csvURL)
        try Data(json.utf8).write(to: jsonURL)

        let loaded = ImportFile.load(from: [
            csvURL,
            directory.appendingPathComponent("missing.csv"),
            jsonURL
        ])

        XCTAssertEqual(loaded.unreadable, 1)
        XCTAssertEqual(loaded.files.map(\.name), ["İstanbul Trip.csv", "Saved Places.json"])
        XCTAssertEqual(loaded.files.map(\.data), [Data(csv.utf8), Data(json.utf8)])

        let batch = TakeoutImporter.buildBatch(files: loaded.files)
        XCTAssertEqual(batch.places.count, 1)
        XCTAssertEqual(batch.places.first?.name, "Galata Kulesi")
    }

    func testCSVWithoutTagsColumnStoresAddressInsteadOfTreatingItAsTags() {
        let csv = "Title,Note,URL,Address\n\"A place\",\"Note\",https://www.google.com/maps/search/41.0,29.0,\"Street 1, City\"\n"
        let result = TakeoutImporter.parseFile(name: "Address list.csv", data: Data(csv.utf8))
        XCTAssertEqual(result.places.count, 1)
        XCTAssertEqual(result.places[0].address, "Street 1, City")
        XCTAssertEqual(result.places[0].tags, [])
        XCTAssertEqual(result.places[0].categoryNames, ["Address list"])
    }
}
