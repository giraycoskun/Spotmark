import XCTest
@testable import Spotmark

final class MapsLinkParserTests: XCTestCase {
    func testEiffelShortLinkExpansionParsesPinnedPlaceNotCamera() {
        let url = "https://www.google.com/maps/place/Tour+Eiffel/@48.8579431,2.292255,812m/data=!3m1!1e3!4m7!3m6!1s0x47e66e2964e34e2d:0x8ddca9ee380ef7e0!8m2!3d48.8583701!4d2.2944813!16zL20vMDJqODE"
        let parsed = MapsLinkParser.parse(url)
        XCTAssertEqual(parsed.kind, .place)
        XCTAssertEqual(parsed.name, "Tour Eiffel")
        XCTAssertEqual(parsed.latitude ?? 0, 48.8583701, accuracy: 0.0000001)
        XCTAssertEqual(parsed.longitude ?? 0, 2.2944813, accuracy: 0.0000001)
        XCTAssertEqual(parsed.featureId, "0x47e66e2964e34e2d:0x8ddca9ee380ef7e0")
        XCTAssertEqual(parsed.featureKey, "8ddca9ee380ef7e0")
        XCTAssertNil(parsed.placeId)
    }

    func testFTIDAndAddressQueryIsSinglePlaceWithoutGuessingNameFromAddress() {
        let url = "https://www.google.com/maps?q=56+Circular+Rd,+Molly+Malone's+Irish+Pub,+Singapore+049411&ftid=0x31da190bc81cca9f:0xa85074372f62d00a&hl=en-SG"
        let parsed = MapsLinkParser.parse(url)
        XCTAssertEqual(parsed.kind, .place)
        XCTAssertEqual(parsed.name, "56 Circular Rd, Molly Malone's Irish Pub, Singapore 049411")
        XCTAssertEqual(parsed.featureKey, "a85074372f62d00a")
        XCTAssertNil(parsed.latitude)
    }

    func testPlaceIDFromQueryIsKeptDistinctFromFTID() {
        let url = "https://www.google.com/maps/place/Acropolis+Museum/@37.9686,23.7284,17z/data=!4m6!3m5!1s0x14a1bd2f7e5a1234:0xabcdef1234567890!8m2!3d37.9686!4d23.7284?query_place_id=ChIJN1t_tDeuEmsRUsoyG83frY4"
        let parsed = MapsLinkParser.parse(url)
        XCTAssertEqual(parsed.kind, .place)
        XCTAssertEqual(parsed.placeId, "ChIJN1t_tDeuEmsRUsoyG83frY4")
        XCTAssertEqual(parsed.featureKey, "abcdef1234567890")
    }

    func testDroppedPinURLProducesCoordinates() {
        let parsed = MapsLinkParser.parse("https://www.google.com/maps/search/41.02564,28.97415")
        XCTAssertEqual(parsed.kind, .place)
        XCTAssertEqual(parsed.name, "Dropped pin")
        XCTAssertEqual(parsed.latitude ?? 0, 41.02564, accuracy: 0.000001)
        XCTAssertEqual(parsed.longitude ?? 0, 28.97415, accuracy: 0.000001)
    }

    func testSearchWithQueryPlaceIDUsesQueryAsName() {
        let parsed = MapsLinkParser.parse("https://www.google.com/maps/search/?api=1&query=Acropolis+Museum&query_place_id=ChIJN1t_tDeuEmsRUsoyG83frY4")
        XCTAssertEqual(parsed.kind, .place)
        XCTAssertEqual(parsed.name, "Acropolis Museum")
        XCTAssertEqual(parsed.placeId, "ChIJN1t_tDeuEmsRUsoyG83frY4")
        XCTAssertNil(parsed.latitude)
    }

    func testAmbiguousSearchWithoutPlaceReferenceIsNotGuessed() {
        let parsed = MapsLinkParser.parse("https://www.google.com/maps/search/Coffee+in+Lisbon")
        XCTAssertEqual(parsed.kind, .ambiguous)
        XCTAssertNil(parsed.name)
        XCTAssertNil(parsed.latitude)
        XCTAssertNil(parsed.placeId)
        XCTAssertNotNil(parsed.message)
    }

    func testListAndContributionLinksAreAmbiguousAndCarryNoPlaceData() {
        for url in [
            "https://www.google.com/maps/placelists/list/JJsYTIW5umJ8dVdHm675Eg",
            "https://www.google.com/maps/contrib/102857274193873601347/place/ChIJVxO1O5msuEcRB6LE9zTfeWs/@51.194868,6.4340959",
            "https://www.google.com/maps/dir/Lisbon/Porto"
        ] {
            let parsed = MapsLinkParser.parse(url)
            XCTAssertEqual(parsed.kind, .ambiguous, url)
            XCTAssertNil(parsed.name, url)
            XCTAssertNil(parsed.latitude, url)
            XCTAssertNil(parsed.placeId, url)
        }
    }

    func testShortLinkWithoutResolutionIsMarkedForResolutionNotGuessed() {
        let parsed = MapsLinkParser.parse("https://maps.app.goo.gl/CdynKSHT16bufnAp9?g_st=it")
        XCTAssertEqual(parsed.kind, .ambiguous)
        XCTAssertTrue(parsed.isShortLink)
        XCTAssertEqual(parsed.sourceURL, "https://maps.app.goo.gl/CdynKSHT16bufnAp9")
        XCTAssertNil(parsed.name)
    }

    func testNonGoogleLinkIsRejected() {
        XCTAssertEqual(MapsLinkParser.parse("https://example.com/maps/place/Somewhere").kind, .notMaps)
        XCTAssertEqual(MapsLinkParser.parse("https://evilgoogle.com/maps/place/Somewhere").kind, .notMaps)
        XCTAssertEqual(MapsLinkParser.parse("not a link").kind, .error)
    }

    func testCIDShortFormDerivesFeatureKeyAndNeedsName() {
        let parsed = MapsLinkParser.parse("https://maps.google.com/?cid=14925188571624524152")
        XCTAssertEqual(parsed.kind, .place)
        XCTAssertNil(parsed.name)
        XCTAssertEqual(parsed.featureKey, String(UInt64("14925188571624524152")!, radix: 16))
        XCTAssertNotNil(parsed.message)
    }

    func testGoogleCountryDomainAndTextExtractionWork() {
        let parsed = MapsLinkParser.parse("Look at this: https://www.google.co.jp/maps/place/%E6%9D%B1%E4%BA%AC%E9%A7%85/@35.681236,139.767125,17z/data=!4m2!3m1!1s0x60188bfbd89f700b:0x277c49ba34ed38!8m2!3d35.681236!4d139.767125.")
        XCTAssertEqual(parsed.kind, .place)
        XCTAssertEqual(parsed.name, "東京駅")
        XCTAssertEqual(parsed.featureKey, "277c49ba34ed38")
    }

    func testZeroCoordinatesAreRejected() {
        XCTAssertNil(PlaceCoordinate.parseLatLng("0,0"))
        XCTAssertNil(PlaceCoordinate.parseLatLng("0.0, 0.0"))
        XCTAssertNotNil(PlaceCoordinate.parseLatLng("38.7, -9.1"))
    }
}
