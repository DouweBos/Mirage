// MirageUITests.swift
// MirageUITests
//
// Runs only on request: UI tests take over the screen.

import XCTest

final class MirageUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunchesAgainstTheMockHost() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-MirageMockHost", "YES"]
        #if os(macOS)
        app.launchArguments += ["-MirageHostWindow", "YES"]
        app.launch()
        XCTAssertTrue(app.staticTexts["123 456"].waitForExistence(timeout: 5))
        #else
        app.launch()
        XCTAssertTrue(app.buttons["Studio Mac"].waitForExistence(timeout: 5) || app.staticTexts["Studio Mac"].exists)
        #endif
    }
}
