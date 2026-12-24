//
//  SettingsAccessibilityUITests.swift
//  wurstfingerUITests
//
//  Checks through the accessibility hierarchy that the host app's controls
//  say what they change, and that the preview-based settings screens stay
//  usable in landscape.
//

import XCTest

final class SettingsAccessibilityUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = UITestApp.make(UITestApp.englishLocaleArguments)
        app.launch()
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
        app = nil
    }

    @MainActor
    private func openSettingsScreen(_ row: String) {
        app.tabBars.buttons["Settings"].tap()
        let element = app.staticTexts[row]
        for _ in 0 ..< 6 where !(element.exists && element.isHittable) {
            app.swipeUp()
        }
        element.tap()
    }

    // MARK: - Names

    @MainActor
    func testSetupSwitchesAreNamedAfterTheirStep() {
        app.tabBars.buttons["Setup"].tap()
        for name in ["Enable keyboard", "Allow full access", "Try the keyboard"] {
            XCTAssertTrue(app.switches[name].waitForExistence(timeout: 2), "No switch named \(name)")
        }
    }

    @MainActor
    func testSizeAndPositionControlsAreNamed() {
        openSettingsScreen("Size & Position")
        let size = app.sliders["Keyboard Size"]
        XCTAssertTrue(size.waitForExistence(timeout: 2))
        XCTAssertEqual(size.value as? String, "100%")
        XCTAssertTrue(app.sliders["Horizontal Position"].exists)
        XCTAssertTrue(app.textFields["Keyboard Size"].exists)
        XCTAssertTrue(app.textFields["Horizontal Position"].exists)
    }

    @MainActor
    func testAspectRatioControlsAreNamed() {
        openSettingsScreen("Key Aspect Ratio")
        let slider = app.sliders["Aspect Ratio"]
        XCTAssertTrue(slider.waitForExistence(timeout: 2))
        XCTAssertEqual(slider.value as? String, "1.00")
        XCTAssertTrue(app.textFields["Aspect Ratio"].exists)
    }

    @MainActor
    func testLanguageRowIsAButtonThatSetsTheDefault() {
        openSettingsScreen("Languages")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Deutsch'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 2), "The language row must be a button")
        XCTAssertFalse(row.label.contains("Default"))
        row.tap()
        XCTAssertTrue(row.label.contains("Default"), "Tapping the row must set the default: \(row.label)")
    }

    // MARK: - Landscape

    /// In landscape the preview is scaled down; its keys must still take taps.
    @MainActor
    func testPreviewKeepsTypingInLandscape() {
        openSettingsScreen("Style")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertFalse(app.buttons["Clear"].exists)
        let key = app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] 'e'")).firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 5))
        key.tap()
        XCTAssertTrue(app.buttons["Clear"].waitForExistence(timeout: 2), "The preview did not type")
    }

    @MainActor
    func testPreviewScreensKeepTheirControlsUsableInLandscape() {
        let screens: [(row: String, control: (XCUIApplication) -> XCUIElement)] = [
            ("Style", { $0.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Classic'")).firstMatch }),
            ("Label Visibility", { $0.switches["Show Letters"] }),
            ("Key Aspect Ratio", { $0.sliders["Aspect Ratio"] }),
            ("Size & Position", { $0.sliders["Keyboard Size"] }),
            ("Haptic Feedback", { $0.staticTexts["Tap Feedback"] }),
        ]
        for screen in screens {
            openSettingsScreen(screen.row)
            XCTAssertTrue(app.staticTexts["Preview"].waitForExistence(timeout: 2))
            XCUIDevice.shared.orientation = .landscapeLeft

            let control = screen.control(app)
            XCTAssertTrue(control.waitForExistence(timeout: 5), "\(screen.row): control missing in landscape")
            let landscape = expectation(
                for: NSPredicate { _, _ in self.app.frame.width > self.app.frame.height }, evaluatedWith: nil
            )
            wait(for: [landscape], timeout: 5)

            let visible = app.frame.inset(by: UIEdgeInsets(
                top: app.navigationBars.firstMatch.frame.maxY, left: 0, bottom: 0, right: 0
            ))
            XCTAssertTrue(control.isHittable, "\(screen.row): control not reachable in landscape")
            XCTAssertTrue(visible.contains(control.frame), "\(screen.row): control clipped at \(control.frame)")

            XCUIDevice.shared.orientation = .portrait
            app.navigationBars.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        }
    }
}
