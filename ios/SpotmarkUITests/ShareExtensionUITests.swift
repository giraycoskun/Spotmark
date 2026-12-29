import XCTest
import UIKit

@MainActor
final class ShareExtensionUITests: XCTestCase {
    private var shareWindow: UIWindow?

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    private func presentShareSheet(for url: URL) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window: UIWindow
        if let scene = scenes.first {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: UIScreen.main.bounds)
        }
        window.frame = UIScreen.main.bounds
        let root = UIViewController()
        root.view.backgroundColor = .systemBackground
        window.rootViewController = root
        shareWindow = window
        window.makeKeyAndVisible()
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        activity.popoverPresentationController?.sourceView = root.view
        activity.popoverPresentationController?.sourceRect = CGRect(x: root.view.bounds.midX, y: root.view.bounds.midY, width: 0, height: 0)
        root.present(activity, animated: true)
    }

    /// Presents the real iOS share sheet from the UI-test runner, shares a public
    /// `maps.app.goo.gl` short link, chooses Spotmark's share extension, saves it, and verifies
    /// that the main app reads the new place from the shared App Group catalog.
    func testShareShortLinkThroughNativeShareSheet() {
        XCUIDevice.shared.orientation = .portrait

        let app = XCUIApplication()
        app.launchArguments = ["--uitesting-reset"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Spotmark"].waitForExistence(timeout: 10))
        app.terminate()
        sleep(1)

        let runner = XCUIApplication(bundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        runner.activate()
        sleep(1)
        presentShareSheet(for: URL(string: "https://maps.app.goo.gl/CdynKSHT16bufnAp9")!)
        sleep(3)

        NSLog("SPOTMARK_SHARE_SHEET_READY")
        let cell = runner.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'shareCell' AND label == 'Spotmark'"))
            .firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 5), "Spotmark should appear in the native share sheet")
        sleep(2)
        cell.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let extensionApp = XCUIApplication(bundleIdentifier: "dev.giraycoskun.spotmark.share")
        let nameField = extensionApp.textFields["share.name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 20), "Share extension should present its review form")
        XCTAssertEqual(nameField.value as? String, "Tour Eiffel", "maps.app.goo.gl link should resolve to the Eiffel Tower")
        NSLog("SPOTMARK_SHARE_UI_READY")
        sleep(8)

        let save = extensionApp.buttons.matching(
            NSPredicate(format: "identifier == 'share.save' OR label CONTAINS[c] 'Save place'")
        ).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5), "The share extension should show its Save place button")
        save.tap()
        sleep(3)

        app.launchArguments = []
        app.launch()
        let placeButton = app.buttons["place.open.Tour Eiffel"]
        XCTAssertTrue(placeButton.waitForExistence(timeout: 10), "Tour Eiffel should be saved in the shared catalog")
        placeButton.tap()
        XCTAssertTrue(app.staticTexts["Tour Eiffel"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["48.858370, 2.294481"].waitForExistence(timeout: 5), "Shared place should keep the pin coordinates")
        XCTAssertFalse(app.staticTexts["Needs review"].exists)
    }
}
