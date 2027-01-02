import XCTest
import UIKit

final class SpotmarkUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testLibrarySearchAndDetail() {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting-reset", "--seed-sample"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Spotmark"].waitForExistence(timeout: 10))
        let subtitle = app.staticTexts["places.subtitle"]
        XCTAssertTrue(subtitle.waitForExistence(timeout: 5))
        XCTAssertTrue(subtitle.label.contains("8 places"), "Expected eight seeded places, got \(subtitle.label)")

        let search = app.textFields["places.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("resturant lisboa")

        // No restaurant in the sample; a multi-token non-match must show the empty state.
        XCTAssertTrue(app.staticTexts["No places match"].waitForExistence(timeout: 5))
        app.buttons["places.clearSearch"].tap()

        search.tap()
        search.typeText("belem")
        let belem = app.buttons["place.open.Pastéis de Belém"]
        XCTAssertTrue(belem.waitForExistence(timeout: 5), "Typo-tolerant accent-folded search should find Pastéis de Belém")
        belem.tap()

        XCTAssertTrue(app.staticTexts["Pastéis de Belém"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["detail.navigate"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Warm custard tart, cinnamon on top"].exists)
    }

    func testPlaceNeedsReviewAndEditingClearsBanner() {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting-reset", "--seed-sample", "--seed-edge-cases"]
        app.launch()

        let search = app.textFields["places.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("coffee")
        let coffee = app.buttons["place.open.Ambiguous coffee search"]
        XCTAssertTrue(coffee.waitForExistence(timeout: 5))
        coffee.tap()

        XCTAssertTrue(app.staticTexts["Needs review"].waitForExistence(timeout: 5))
        app.buttons["detail.edit"].tap()
        let name = app.textFields["edit.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText(" reviewed")
        let city = app.textFields["edit.city"]
        city.tap()
        city.typeText("Lisboa")
        app.buttons["edit.save"].tap()

        XCTAssertFalse(app.staticTexts["Needs review"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Ambiguous coffee search reviewed"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Lisboa"].waitForExistence(timeout: 5))
    }

    func testNavigateOpensGoogleMapsLinkInBrowserOnSimulator() {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting-reset", "--seed-sample"]
        app.launch()
        let placeButton = app.buttons["place.open.Time Out Market Lisboa"]
        XCTAssertTrue(placeButton.waitForExistence(timeout: 10))
        placeButton.tap()

        let navigate = app.buttons["detail.navigate"]
        XCTAssertTrue(navigate.waitForExistence(timeout: 5))
        navigate.tap()

        // Simulators do not ship Google Maps, so Spotmark's universal link falls back to Safari.
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 15), "Tapping Navigate should hand off the Google Maps link to the browser")
    }

    func testMapShowsPinnedPlaceAndImportPreview() {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting-reset", "--seed-sample", "--tab", "map", "--map-tag", "sunset", "--map-place", "Miradouro da Senhora do Monte"]
        app.launch()

        XCTAssertTrue(app.staticTexts["1 tagged #sunset"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Miradouro da Senhora do Monte"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["map.navigate"].exists)
        XCTAssertTrue(app.buttons["map.details"].exists)

        app.tabBars.buttons["Import"].tap()
        XCTAssertTrue(app.buttons["import.samples"].waitForExistence(timeout: 5))
        app.buttons["import.samples"].tap()
        XCTAssertTrue(app.navigationBars["Review import"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["8 places ready"].exists)
        app.buttons["preview.import"].tap()
        XCTAssertTrue(app.staticTexts["Last import complete"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Added 0 places · Updated 8 existing places"].waitForExistence(timeout: 5))
    }

    func testPasteMapsLinkOpensReviewAndSaves() {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting-reset"]
        app.launch()

        UIPasteboard.general.string = "https://www.google.com/maps/place/Tour+Eiffel/@48.8579431,2.292255,812m/data=!3m1!1e3!4m6!3m5!1s0x47e66e2964e34e2d:0x8ddca9ee380ef7e0!8m2!3d48.8583701!4d2.2944813"

        let addButton = app.buttons["places.add"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 10))
        addButton.tap()
        let pasteItem = app.buttons["Paste Google Maps link"]
        XCTAssertTrue(pasteItem.waitForExistence(timeout: 5), "Add menu should show Paste Google Maps link")
        pasteItem.tap()

        let pasteButton = app.buttons["paste.link"]
        XCTAssertTrue(pasteButton.waitForExistence(timeout: 10), "Paste sheet should show the system Paste button")
        pasteButton.tap()

        let name = app.textFields["share.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10), "Paste should open the review sheet")
        XCTAssertEqual(name.value as? String, "Tour Eiffel")
        app.buttons["share.save"].tap()
        XCTAssertTrue(app.buttons["place.open.Tour Eiffel"].waitForExistence(timeout: 10))
    }
}
