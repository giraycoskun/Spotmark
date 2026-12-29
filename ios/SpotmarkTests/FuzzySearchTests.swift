import XCTest
@testable import Spotmark

final class FuzzySearchTests: XCTestCase {
    private let categories = [
        Category(id: "c1", name: "Food & drink", colorHex: "#C28A1A", createdAt: Date()),
        Category(id: "c2", name: "Outdoors", colorHex: "#5E8C4A", createdAt: Date())
    ]

    private func place(
        _ name: String,
        city: String = "",
        address: String = "",
        tags: [String] = [],
        categoryIds: [String] = [],
        note: String = "",
        importedNote: String = ""
    ) -> Place {
        Place(name: name, city: city, address: address, note: note, importedNote: importedNote, tags: tags, categoryIds: categoryIds)
    }

    func testAccentAndTurkishFoldingMatchesAcrossFields() {
        let belem = place("Pastéis de Belém", city: "Lisboa", tags: ["classic"])
        let istanbul = place("İstanbul Kafeleri", city: "İstanbul")
        let galata = place("Galata Kulesi", city: "İstanbul", tags: ["manzara"])

        XCTAssertEqual(FuzzySearch.rank(places: [belem, istanbul, galata], categories: categories, query: "pasteis").map(\.name), ["Pastéis de Belém"])
        XCTAssertEqual(FuzzySearch.rank(places: [belem, istanbul, galata], categories: categories, query: "belem").map(\.name), ["Pastéis de Belém"])
        XCTAssertEqual(FuzzySearch.rank(places: [belem, istanbul, galata], categories: categories, query: "istanbul").map(\.name).sorted(), ["Galata Kulesi", "İstanbul Kafeleri"])
        XCTAssertEqual(FuzzySearch.rank(places: [belem, istanbul, galata], categories: categories, query: "kapalicarsi").count, 0)
    }

    func testTypoSearchFindsRestaurantAndCoffee() {
        let restaurant = place("Cantina Restaurant", city: "Lisbon")
        let coffee = place("Morning Coffee Lab", city: "Lisbon")
        let museum = place("City Museum", city: "Lisbon")

        XCTAssertEqual(FuzzySearch.rank(places: [restaurant, coffee, museum], categories: categories, query: "resturant").map(\.name), ["Cantina Restaurant"])
        XCTAssertEqual(FuzzySearch.rank(places: [restaurant, coffee, museum], categories: categories, query: "cofee").map(\.name), ["Morning Coffee Lab"])
        XCTAssertEqual(FuzzySearch.rank(places: [restaurant, coffee, museum], categories: categories, query: "museam").map(\.name), ["City Museum"])
    }

    func testSubsequenceFindsAbbreviatedWords() {
        let starbucks = place("Starbucks Reserve", city: "Istanbul")
        let other = place("Blue Bottle", city: "Tokyo")
        XCTAssertEqual(FuzzySearch.rank(places: [starbucks, other], categories: categories, query: "starbks").map(\.name), ["Starbucks Reserve"])
    }

    func testMultiTokenQueryMatchesAcrossDifferentFields() {
        let coffeeLisbon = place("Morning Coffee Lab", city: "Lisbon", tags: ["wifi"])
        let coffeePorto = place("Morning Coffee Lab", city: "Porto", tags: ["wifi"])
        let museumLisbon = place("City Museum", city: "Lisbon")

        let results = FuzzySearch.rank(places: [coffeeLisbon, coffeePorto, museumLisbon], categories: categories, query: "coffee lisbon")
        XCTAssertEqual(results.map(\.city), ["Lisbon"])
        XCTAssertEqual(results.first?.name, "Morning Coffee Lab")
    }

    func testEveryTokenMustMatch() {
        let placeA = place("Time Out Market", city: "Lisboa", tags: ["food"])
        let placeB = place("Time Out Market", city: "Porto", tags: ["food"])
        XCTAssertTrue(FuzzySearch.rank(places: [placeA, placeB], categories: categories, query: "market lisboa").map(\.name) == ["Time Out Market"])
        XCTAssertTrue(FuzzySearch.rank(places: [placeA, placeB], categories: categories, query: "market lisboa sushi").isEmpty)
    }

    func testSearchCoversTagsCategoryNamesAndPersonalNotes() {
        let placeA = place("Casa do Bairro", city: "Lisboa", tags: ["brunch", "terrace"], categoryIds: ["c1"], note: "Ask for the corner table by the window")
        let placeB = place("Quinta Verde", city: "Sintra", categoryIds: ["c2"], note: "Bring a picnic blanket")

        XCTAssertEqual(FuzzySearch.rank(places: [placeA, placeB], categories: categories, query: "terrace").map(\.name), ["Casa do Bairro"])
        XCTAssertEqual(FuzzySearch.rank(places: [placeA, placeB], categories: categories, query: "brnch").map(\.name), ["Casa do Bairro"])
        XCTAssertEqual(FuzzySearch.rank(places: [placeA, placeB], categories: categories, query: "outdoors").map(\.name), ["Quinta Verde"])
        XCTAssertEqual(FuzzySearch.rank(places: [placeA, placeB], categories: categories, query: "picnic").map(\.name), ["Quinta Verde"])
        XCTAssertEqual(FuzzySearch.rank(places: [placeA, placeB], categories: categories, query: "corner wndow").map(\.name), ["Casa do Bairro"])
    }

    func testImportedNoteIsSearchableAfterEdits() {
        let placeA = place("Old Bookshop", city: "Lisboa", note: "Updated lunch plan", importedNote: "Original recommendation from Marta")
        XCTAssertEqual(FuzzySearch.rank(places: [placeA], categories: categories, query: "marta").map(\.name), ["Old Bookshop"])
        XCTAssertEqual(FuzzySearch.rank(places: [placeA], categories: categories, query: "lunch").map(\.name), ["Old Bookshop"])
    }

    func testNameMatchesRankAboveNoteMatches() {
        let nameMatch = place("Coffee Corner", city: "Lisboa")
        let noteMatch = place("Corner Shop", city: "Lisboa", note: "good coffee beans")
        let results = FuzzySearch.rank(places: [noteMatch, nameMatch], categories: categories, query: "coffee")
        XCTAssertEqual(results.first?.name, "Coffee Corner")
        XCTAssertEqual(results.count, 2)
    }

    func testEmptyQueryReturnsNewestFirst() {
        let older = Place(name: "Older", createdAt: Date(timeIntervalSince1970: 100), updatedAt: Date(timeIntervalSince1970: 100))
        let newer = Place(name: "Newer", createdAt: Date(timeIntervalSince1970: 200), updatedAt: Date(timeIntervalSince1970: 200))
        XCTAssertEqual(FuzzySearch.rank(places: [older, newer], categories: categories, query: "   ").map(\.name), ["Newer", "Older"])
    }

    func testShortTypoDoesNotMatchEverything() {
        // Three-letter tokens only match by substring/prefix, never by edit distance.
        XCTAssertEqual(FuzzySearch.fieldScore(token: "cat", field: "cut"), 0)
        XCTAssertEqual(FuzzySearch.fieldScore(token: "cat", field: "category"), 1.25)
        XCTAssertEqual(FuzzySearch.fieldScore(token: "cat", field: "bobcat"), 1.0)
        XCTAssertGreaterThan(FuzzySearch.fieldScore(token: "brnch", field: "brunch"), 0)
        XCTAssertEqual(FuzzySearch.fieldScore(token: "xyz", field: "brunch"), 0)
    }

    func testDamerauTranspositionCountsAsOneEdit() {
        XCTAssertEqual(FuzzySearch.damerauLevenshtein("lisobn", "lisbon"), 1)
        XCTAssertEqual(FuzzySearch.damerauLevenshtein("restaurant", "restaurant"), 0)
        XCTAssertEqual(FuzzySearch.damerauLevenshtein("belm", "belem"), 1)
    }
}
