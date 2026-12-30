//
//  TodayTests.swift
//  CycleOneUITests
//

import XCTest

@MainActor
final class TodayTests: AppTestCase {
    // MARK: Welcome

    func testTheFirstMinuteLeadsToAnEstimate() {
        launch("-ui-testing-welcome")
        see(element("Welcome_Next"), timeout: 30).tap()
        see(element("Welcome_Skip"))
        element("Calendar_Previous").tap()
        element("Calendar_Next").tap()
        press("Day_\(day(0))")
        XCTAssertTrue(isSelected("Day_\(day(0))"))
        scroll(to: app.buttons["Increment"].firstMatch)
        app.buttons["Increment"].firstMatch.tap()
        see(text(containing: "6 days"))
        element("Welcome_Next").tap()
        see(text(containing: "prevent a pregnancy"))
        flip("Welcome_Fertility")
        element("Welcome_Next").tap()

        see(element("CycleDial"))
        XCTAssertTrue(element("CycleDial").label.contains("Day 1 of your period"))
        // Only today was logged, since the rest of the period is still to come.
        XCTAssertTrue(isSelected("Flow_medium"))
        XCTAssertFalse(element("Today_FertileWindow").exists)
    }

    func testSkippingTheQuestionsAndMarkingAPeriodLater() {
        launch("-ui-testing-welcome")
        see(element("Welcome_Next"), timeout: 30).tap()
        see(element("Welcome_Skip")).tap()
        see(element("Welcome_Fertility"))
        element("Welcome_Next").tap()

        see(element("Today_PickDays")).tap()
        XCTAssertFalse(isEnabled("PeriodPicker_Save"))
        press("Day_\(day(0))")
        press("Day_\(day(0))")
        press("Day_\(day(0))")
        element("PeriodPicker_Save").tap()
        XCTAssertTrue(see(element("CycleDial")).label.contains("Day 1"))
    }

    // MARK: Dial

    func testLookingAroundTheDial() {
        launch()
        let dial = see(element("CycleDial"), timeout: 30)
        XCTAssertTrue(dial.label.contains("Day 12"))
        XCTAssertTrue(dial.label.contains("Period likely in 18 days"))

        // From the top of the ring to the right-hand side: a quarter of the way round.
        dial.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05))
            .press(forDuration: 0.05, thenDragTo: dial.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)))
        expectation(for: NSPredicate(format: "NOT label CONTAINS 'Day 12'"), evaluatedWith: dial)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(dial.label.contains("Day 8"), dial.label)

        // The button sits in the middle, under the date.
        dial.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.71)).tap()
        expectation(for: NSPredicate(format: "label CONTAINS 'Day 12'"), evaluatedWith: dial)
        waitForExpectations(timeout: 5)
    }

    // MARK: Logging

    func testFlowTakesOneTap() {
        launch()
        see(element("CycleDial"), timeout: 30)
        press("Flow_spotting")
        XCTAssertTrue(isSelected("Flow_spotting"))
        press("Flow_none")
        XCTAssertTrue(isSelected("Flow_none"))
        // Day 12 with a heavy day is still too soon to be a new cycle.
        press("Flow_heavy")
        app.swipeDown()
        XCTAssertTrue(element("CycleDial").label.contains("Day 12"))
    }

    func testTickingOffMedication() {
        launch()
        see(element("CycleDial"), timeout: 30)
        press("Medication_Iron")
        XCTAssertTrue(isSelected("Medication_Iron"))
        press("Medication_Iron")
        XCTAssertFalse(isSelected("Medication_Iron"))
    }

    func testLaterPeriodsUnfold() {
        launch()
        see(element("CycleDial"), timeout: 30)
        press("Today_LaterPeriods")
        see(text(containing: "give or take"))
    }

    func testAnEmptyLogAsksForTheLastPeriod() {
        launch("-ui-testing-empty")
        see(element("Today_PickDays"), timeout: 30)
        press("Today_LogButton")
        see(element("Log_DoneButton"))
        press("Mood_happy")
        element("Log_DoneButton").tap()
        see(element("Today_PickDays"))
        open(.insights)
        see(text(containing: "starting values"))
        press("Insights_History")
        see(text(containing: "Mark the days of a period"))
    }

    // MARK: Lock

    func testNothingShowsUntilTheOwnerUnlocks() {
        launch("-ui-testing-locked")
        enterPasscode()
        see(element("CycleDial"), timeout: 20)

        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        app.activate()
        enterPasscode()
        see(element("CycleDial"), timeout: 20)
    }

    /// The simulator takes anything as its passcode.
    private func enterPasscode() {
        let field = XCUIApplication(bundleIdentifier: "com.apple.springboard").secureTextFields.firstMatch
        see(field, timeout: 30)
        XCTAssertFalse(element("CycleDial").exists)
        field.typeText("1234\n")
    }
}
