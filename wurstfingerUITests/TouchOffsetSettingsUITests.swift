//
//  TouchOffsetSettingsUITests.swift
//  wurstfingerUITests
//
//  Verifies the Touch Correction settings page (spec §6) is reachable and
//  shows its core controls: the toggle, the explicit hand-posture choice
//  (§6.3), the learned-offset visualization and the reset controls.
//

import XCTest

final class TouchOffsetSettingsUITests: XCTestCase {
    /// Settings rows are created lazily, so one below the fold is missing from
    /// the accessibility hierarchy until it is scrolled into view.
    @MainActor
    private func scrollToElement(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 6) {
        _ = element.waitForExistence(timeout: 2)
        for _ in 0 ..< maxSwipes where !element.isHittable {
            app.swipeUp()
        }
    }

    @MainActor
    func testTouchCorrectionPageShowsControls() {
        // Force English so the assertions are locale-independent (the simulator
        // may be German, where the tabs read "Einstellungen" etc.). The factory
        // also redirects the shared store, so toggling the setting below cannot
        // reach the app group the user's own keyboard reads.
        let app = UITestApp.make(UITestApp.englishLocaleArguments)
        app.launchEnvironment["FORCE_APPEARANCE"] = "light"
        app.launch()

        let settingsTab = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 5), "Settings tab missing")
        settingsTab.tap()

        let row = app.staticTexts["Touch Correction"]
        scrollToElement(row, in: app)
        XCTAssertTrue(row.isHittable, "Touch Correction row missing")
        row.tap()

        XCTAssertTrue(
            app.switches["Correct my typing"].waitForExistence(timeout: 5),
            "Master toggle missing"
        )
        XCTAssertTrue(
            app.staticTexts["Learned adjustments"].waitForExistence(timeout: 3),
            "Visualization section missing"
        )
        // The posture is an explicit choice presented as a compact picker.
        XCTAssertTrue(
            app.staticTexts["How do you type?"].waitForExistence(timeout: 3),
            "Posture picker missing"
        )

        // The form creates its rows lazily, and this one is below the fold on
        // a small phone.
        let resetButton = app.buttons["Reset everything"]
        scrollToElement(resetButton, in: app)
        XCTAssertTrue(resetButton.isHittable, "Reset control missing")

        // Statistics live on their own subpage now.
        let statsLink = app.buttons["Statistics"]
        XCTAssertTrue(statsLink.waitForExistence(timeout: 3), "Statistics link missing")
        statsLink.tap()
        XCTAssertTrue(
            app.staticTexts["Error rate"].waitForExistence(timeout: 3),
            "Error-rate statistics missing on the subpage"
        )
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // The toggle is interactive.
        let toggle = app.switches["Correct my typing"]
        for _ in 0 ..< 3 where !toggle.isHittable {
            app.swipeDown()
        }
        XCTAssertTrue(toggle.isHittable, "Toggle missing after back")
        toggle.tap()
    }
}
