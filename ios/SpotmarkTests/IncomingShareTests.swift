import XCTest
@testable import Spotmark

final class IncomingShareTests: XCTestCase {
    func testParserAcceptsMapsURLs() {
        let url = URL(string: "https://maps.app.goo.gl/CdynKSHT16bufnAp9?g_st=it")!
        XCTAssertEqual(IncomingShareParser.text(from: url), "https://maps.app.goo.gl/CdynKSHT16bufnAp9?g_st=it")
    }

    func testParserDecodesSpotmarkShareLinks() {
        XCTAssertEqual(
            IncomingShareParser.text(from: URL(string: "spotmark://share?url=https%3A%2F%2Fmaps.app.goo.gl%2Fabc")!),
            "https://maps.app.goo.gl/abc"
        )
        XCTAssertEqual(
            IncomingShareParser.text(from: URL(string: "spotmark://share?text=Tour%20Eiffel%20https%3A%2F%2Fmaps.app.goo.gl%2Fabc")!),
            "Tour Eiffel https://maps.app.goo.gl/abc"
        )
    }

    func testParserRejectsUnsupportedLinks() {
        XCTAssertNil(IncomingShareParser.text(from: URL(string: "spotmark://share")!))
        XCTAssertNil(IncomingShareParser.text(from: URL(string: "file:///tmp/place.csv")!))
    }

    func testParserTrimsPastedTextAndRejectsEmptyClipboard() {
        XCTAssertEqual(
            IncomingShareParser.text(fromPasted: "  https://maps.app.goo.gl/abc \n"),
            "https://maps.app.goo.gl/abc"
        )
        XCTAssertNil(IncomingShareParser.text(fromPasted: nil))
        XCTAssertNil(IncomingShareParser.text(fromPasted: ""))
        XCTAssertNil(IncomingShareParser.text(fromPasted: " \n\t "))
    }
}
