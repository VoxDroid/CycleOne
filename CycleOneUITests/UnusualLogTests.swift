//
//  UnusualLogTests.swift
//  CycleOneUITests
//

import XCTest

/// What the app says when a log is out of the ordinary.
@MainActor
final class UnusualLogTests: AppTestCase {
    override func setUp() async throws {
        try await super.setUp()
        launch("-ui-testing-unusual")
        see(element("CycleDial"), timeout: 30)
    }

    func testNotesPointToADoctorAndNameTheirSource() {
        open(.insights)
        let basis = see(element("Insights_Basis")).label
        XCTAssertTrue(basis.contains("estimates are less certain"), basis)
        XCTAssertTrue(basis.contains("left out"), basis)
        for words in ["shorter than 21 days", "longer than 35 days", "between periods in 6", "pain of 8 or more"] {
            scroll(to: app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch)
        }
        XCTAssertTrue(app.links["NICHD (NIH)"].firstMatch.exists)
    }

    func testATemperatureRiseMovesTheEstimate() {
        scroll(to: app.staticTexts["Ovulation, from your temperature"].firstMatch)
        open(.insights)
        scroll(to: app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'It went up on'")).firstMatch)
    }

    func testBleedingBetweenPeriodsIsListedWithItsCycle() {
        open(.insights)
        press("Insights_History")
        press("History_\(day(-20 - 37))")
        see(text(containing: "Bleeding between periods"))
    }
}
