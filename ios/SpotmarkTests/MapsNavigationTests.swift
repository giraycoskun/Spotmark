import XCTest
@testable import Spotmark

final class MapsNavigationTests: XCTestCase {
    private func queryItems(_ url: URL) -> [String: String] {
        let components = URLComponents(url: url, resolvingAgainstBaseURL: true)
        var result: [String: String] = [:]
        for item in components?.queryItems ?? [] {
            result[item.name] = item.value ?? ""
        }
        return result
    }

    func testNavigationUsesCoordinatesAndPlaceIDWhenAvailable() throws {
        let place = Place(
            name: "Time Out Market Lisboa",
            city: "Lisboa",
            latitude: 38.70692,
            longitude: -9.14585,
            placeId: "ChIJN1t_tDeuEmsRUsoyG83frY4"
        )
        let url = try XCTUnwrap(GoogleMapsNavigation.navigationURL(for: place))
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: true))
        XCTAssertEqual(components.scheme, "https")
        XCTAssertEqual(components.host, "www.google.com")
        XCTAssertEqual(components.path, "/maps/dir/")
        let items = queryItems(url)
        XCTAssertEqual(items["api"], "1")
        XCTAssertEqual(items["destination"], "38.706920,-9.145850")
        XCTAssertEqual(items["destination_place_id"], "ChIJN1t_tDeuEmsRUsoyG83frY4")
        XCTAssertEqual(items["travelmode"], "driving")
    }

    func testNavigationFallsBackToNameAndCityWithoutCoordinates() throws {
        let place = Place(name: "Acropolis Museum", city: "Athens", placeId: "ChIJN1t_tDeuEmsRUsoyG83frY4")
        let items = queryItems(try XCTUnwrap(GoogleMapsNavigation.navigationURL(for: place)))
        XCTAssertEqual(items["destination"], "Acropolis Museum, Athens")
        XCTAssertEqual(items["destination_place_id"], "ChIJN1t_tDeuEmsRUsoyG83frY4")
    }

    func testNavigationDoesNotRepeatCityAlreadyInName() throws {
        let place = Place(name: "Lisboa Cafe", city: "Lisboa", address: "Rua 1")
        let items = queryItems(try XCTUnwrap(GoogleMapsNavigation.navigationURL(for: place)))
        XCTAssertEqual(items["destination"], "Lisboa Cafe")
        XCTAssertNil(items["destination_place_id"])
    }

    func testPlaceURLUsesQueryPlaceIDAndCoordinates() throws {
        let place = Place(name: "Somewhere", latitude: 41.02564, longitude: 28.97415, placeId: "ChIJplace")
        let url = try XCTUnwrap(GoogleMapsNavigation.placeURL(for: place))
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: true))
        XCTAssertEqual(components.path, "/maps/search/")
        let items = queryItems(url)
        XCTAssertEqual(items["query"], "41.025640,28.974150")
        XCTAssertEqual(items["query_place_id"], "ChIJplace")
        XCTAssertEqual(items["api"], "1")
    }

    func testPlaceWithNoUsableFieldsHasNoNavigationURL() {
        let empty = Place(name: "   ")
        XCTAssertNil(GoogleMapsNavigation.navigationURL(for: empty))
        XCTAssertNil(GoogleMapsNavigation.placeURL(for: empty))
    }

    func testAddressOnlyPlaceStillNavigates() throws {
        let place = Place(name: "", address: "56 Circular Rd, Singapore")
        let items = queryItems(try XCTUnwrap(GoogleMapsNavigation.navigationURL(for: place)))
        XCTAssertEqual(items["destination"], "56 Circular Rd, Singapore")
    }

    func testDecodingFalseAndNullCoordinatesAreNotUsed() throws {
        let calendar = Place(
            name: "Null Island Trap",
            address: "Somewhere real",
            latitude: 0,
            longitude: 0,
            placeId: "ChIJnull"
        )
        XCTAssertNil(calendar.coordinate)
        let items = queryItems(try XCTUnwrap(GoogleMapsNavigation.navigationURL(for: calendar)))
        XCTAssertEqual(items["destination"], "Null Island Trap")
        XCTAssertEqual(items["destination_place_id"], "ChIJnull")
    }
}
