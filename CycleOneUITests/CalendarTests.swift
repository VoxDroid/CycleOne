//
//  CalendarTests.swift
//  CycleOneUITests
//

import XCTest

@MainActor
final class CalendarTests: AppTestCase {
    override func setUp() async throws {
        try await super.setUp()
        launch()
        see(element("CycleDial"), timeout: 30)
        open(.calendar)
        see(element("Calendar_Month"))
    }

    func testMovingBetweenMonths() {
        let title = element("Calendar_Month")
        let start = title.label
        XCTAssertFalse(element("Calendar_Today").exists)

        element("Calendar_Previous").tap()
        expectation(for: NSPredicate(format: "label != %@", start), evaluatedWith: title)
        waitForExpectations(timeout: 5)
        let earlier = title.label

        element("Calendar_Next").tap()
        expectation(for: NSPredicate(format: "label == %@", start), evaluatedWith: title)
        waitForExpectations(timeout: 5)

        // Swiping does the same. The rows below the month name are the grid.
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.35))
        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.36))
        left.press(forDuration: 0.02, thenDragTo: right)
        expectation(for: NSPredicate(format: "label == %@", earlier), evaluatedWith: title)
        waitForExpectations(timeout: 5)
        right.press(forDuration: 0.02, thenDragTo: left)
        expectation(for: NSPredicate(format: "label == %@", start), evaluatedWith: title)
        waitForExpectations(timeout: 5)

        element("Calendar_Previous").tap()
        see(element("Calendar_Today")).tap()
        expectation(for: NSPredicate(format: "label == %@", start), evaluatedWith: title)
        waitForExpectations(timeout: 5)
    }

    func testADayShowsWhatWasLogged() {
        openMonth(of: -10)
        press("Day_\(day(-10))")
        scroll(to: text(containing: "Flow: Heavy"))
        press("Calendar_LogButton")
        see(element("Log_DoneButton"))
        press("Flow_light")
        element("Log_DoneButton").tap()
        see(text(containing: "Flow: Light"))
    }

    func testDaysAreReadWithTheirMeaning() {
        openMonth(of: -11)
        XCTAssertTrue(element("Day_\(day(-11))").label.contains("Period"))
    }

    func testComingDaysSayWhatIsLikely() {
        // Day 16 of the sample log, counting back 14 days from the next period.
        openMonth(of: 4)
        XCTAssertTrue(element("Day_\(day(4))").label.contains("Likely ovulation"))
        press("Day_\(day(4))")
        XCTAssertFalse(element("Calendar_LogButton").exists)
        openMonth(of: 18)
        press("Day_\(day(18))")
        see(app.staticTexts["Likely period"].firstMatch)
        // Tapping the name of the month is the short way home.
        element("Calendar_Today").tap()
        see(element("Day_\(day(0))"))
    }

    func testMarkingAndClearingPeriodDays() {
        element("Calendar_EditPeriod").tap()
        see(element("PeriodPicker_Save"))
        element("PeriodPicker_Cancel").tap()

        element("Calendar_EditPeriod").tap()
        see(element("PeriodPicker_Save"))
        openMonth(of: -11)
        press("Day_\(day(-11))")
        element("PeriodPicker_Save").tap()
        open(.today)
        // Without its first day the period starts a day later.
        wait(for: element("CycleDial"), toBe: "value CONTAINS 'Day 11'")
    }

    func testPeriodDaysThatCannotBeSaved() {
        launch("-ui-testing-broken")
        see(element("CycleDial"), timeout: 30)
        open(.calendar)
        press("Calendar_EditPeriod")
        press("Day_\(day(0))")
        element("PeriodPicker_Save").tap()
        see(app.alerts.firstMatch).buttons["Cancel"].tap()
        XCTAssertTrue(element("PeriodPicker_Save").exists, "What was picked is still there")
    }

    func testTheWholeYear() {
        element("Calendar_Year").tap()
        let title = see(element("Year_Title"))
        let year = Int(title.label) ?? 0
        XCTAssertGreaterThan(year, 2025)
        element("Year_Previous").tap()
        XCTAssertEqual(title.label, "\(year - 1)")
        press("Year_Month6")
        // A month opens in the calendar.
        see(element("Calendar_Month"))
        XCTAssertTrue(element("Calendar_Month").label.contains("June \(year - 1)"))
        element("Calendar_Year").tap()
        see(title)
        element("Year_Next").tap()
        XCTAssertEqual(title.label, "\(year)")
    }

    private func openMonth(of offset: Int) {
        if !element("Day_\(day(offset))").exists {
            element(offset < 0 ? "Calendar_Previous" : "Calendar_Next").tap()
        }
        see(element("Day_\(day(offset))"))
    }
}
