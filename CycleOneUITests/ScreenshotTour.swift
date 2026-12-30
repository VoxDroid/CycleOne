//
//  ScreenshotTour.swift
//  CycleOneUITests
//

import XCTest

/// Walks through every screen and keeps a picture of each, to look at the design on a real simulator.
@MainActor
final class ScreenshotTour: XCTestCase {
    func testLaunches() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        XCTAssertTrue(app.buttons["Today_LogButton"].waitForExistence(timeout: 30))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "today"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
