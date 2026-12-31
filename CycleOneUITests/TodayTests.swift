//
//  TodayTests.swift
//  CycleOneUITests
//

import XCTest

@MainActor
final class TodayTests: AppTestCase {
    // MARK: Dial

    func testLookingAroundTheDial() {
        launch()
        XCTAssertTrue(dial.contains("Day 12"), dial)
        XCTAssertTrue(dial.contains("Period likely in 18 days"), dial)

        // From the top of the ring to the right-hand side: a quarter of the way round.
        let ring = element("CycleDial")
        ring.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08))
            .press(forDuration: 0.05, thenDragTo: ring.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)))
        wait(for: ring, toBe: "value CONTAINS 'Day 8'")

        // The day the dial points at can be opened.
        press("Dial_OpenDay")
        see(element("Log_DoneButton")).tap()
        // The button sits in the middle, under the date.
        ring.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.71)).tap()
        wait(for: ring, toBe: "value CONTAINS 'Day 12'")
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
        see(element("Undo"))
        app.swipeDown()
        XCTAssertTrue(dial.contains("Day 12"), dial)
    }

    func testAWrongTapCanBeTakenBack() {
        launch()
        see(element("CycleDial"), timeout: 30)
        press("Mood_sad")
        XCTAssertTrue(isSelected("Mood_sad"))
        see(element("Undo")).tap()
        XCTAssertTrue(element("Undo").waitForNonExistence(timeout: 5))
        XCTAssertTrue(isSelected("Mood_happy"))
        // The offer goes away by itself.
        press("Mood_sad")
        see(element("Undo"))
        XCTAssertTrue(element("Undo").waitForNonExistence(timeout: 12))
        XCTAssertTrue(isSelected("Mood_sad"))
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

    // MARK: Is it still going?

    /// Marks a period that began some days ago, without an answer for today.
    private func startPeriod(daysAgo: Int, lasting length: Int) {
        launch("-ui-testing-empty")
        see(element("Today_PickDays"), timeout: 30).tap()
        see(element("PeriodPicker_Save"))
        showDay(-daysAgo)
        press("Day_\(day(-daysAgo))")
        for offset in length - daysAgo ... 0 {
            showDay(offset)
            press("Day_\(day(offset))")
        }
        element("PeriodPicker_Save").tap()
        see(element("Today_PeriodQuestion"))
    }

    private func showDay(_ offset: Int) {
        for button in ["Calendar_Previous", "Calendar_Next"] where !element("Day_\(day(offset))").exists {
            element(button).tap()
        }
    }

    func testSayingAPeriodGoesOn() {
        startPeriod(daysAgo: 2, lasting: 2)
        press("Period_Continue")
        XCTAssertTrue(dial.contains("Day 3 of your period"), dial)
        XCTAssertTrue(element("Today_PeriodQuestion").waitForNonExistence(timeout: 5))
        see(element("Undo")).tap()
        see(element("Today_PeriodQuestion"))
        press("Period_End")
        XCTAssertTrue(element("Today_PeriodQuestion").waitForNonExistence(timeout: 5))
        XCTAssertTrue(isSelected("Flow_none"))
    }

    func testAPeriodThatEndedOnADayNobodyLogged() {
        startPeriod(daysAgo: 3, lasting: 1)
        press("Period_End")
        // Which day was the last one is for the person to say.
        see(element("PeriodPicker_Cancel")).tap()
        see(element("CycleDial"))
    }

    // MARK: Situations

    func testAPregnancyAndWhatComesAfter() {
        launch("-ui-testing-situation", "pregnant")
        see(element("Today_Pregnancy"), timeout: 30)
        see(text(containing: "1 weeks"))
        press("Today_ChangeSituation")
        see(element("Situation_Cancel")).tap()
        press("Today_ChangeSituation")
        press("Situation_Remove")
        see(element("CycleDial"))
    }

    func testAfterAPregnancy() {
        launch("-ui-testing-situation", "pregnant")
        see(element("Today_Pregnancy"), timeout: 30)
        press("Today_ChangeSituation")
        press("Situation_postpartum")
        press("Situation_Save")
        see(element("Today_Paused"))
        press("Today_ChangeSituation")
        press("Situation_tracking")
        press("Situation_Save")
        see(element("Today_PickDays"))
    }

    func testBirthControlHasItsPlaceOnToday() {
        launch("-ui-testing-method", "pill")
        see(element("CycleDial"), timeout: 30)
        press("BirthControl_Done")
        XCTAssertTrue(isSelected("BirthControl_Done"))
        XCTAssertFalse(element("Today_FertileWindow").exists)
        press("Today_LogButton")
        see(element("Log_DoneButton"))
        press("Log_BirthControl")
        XCTAssertFalse(isSelected("Log_BirthControl"))
        element("Log_DoneButton").tap()
        XCTAssertFalse(isSelected("BirthControl_Done"))
    }

    func testAMethodWithNothingToDoToday() {
        launch("-ui-testing-method", "ring")
        see(element("CycleDial"), timeout: 30)
        scroll(to: element("BirthControl_Outlook"))
        XCTAssertTrue(element("BirthControl_Outlook").label.contains("Take the ring out"))
    }

    // MARK: Trouble

    func testAChangeThatCannotBeSaved() {
        launch("-ui-testing-broken")
        see(element("CycleDial"), timeout: 30)
        press("Mood_sad")
        see(app.alerts.firstMatch).buttons["Try again"].tap()
        see(app.alerts.firstMatch)
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(isSelected("Mood_happy"), "The screen shows what is really stored")

        open(.settings)
        press("Settings_Medications")
        press("Medication_Add")
        type("Zinc", into: "Medication_Name")
        press("Medication_Save")
        see(app.alerts.firstMatch).buttons["Cancel"].tap()
        XCTAssertTrue(element("Medication_Name").exists, "What was typed is still there")
        element("Medication_Cancel").tap()

        open(.today)
        press("Today_LogButton")
        see(element("Log_DoneButton"))
        press("Energy_low")
        element("Log_DoneButton").tap()
        see(app.alerts.firstMatch).buttons["Try again"].tap()
        see(app.alerts.firstMatch).buttons["Cancel"].tap()
        XCTAssertTrue(element("Log_DoneButton").exists, "What was typed is still there")
        XCTAssertTrue(isSelected("Energy_low"))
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
        XCTAssertFalse(element("CycleDial").exists && element("CycleDial").isHittable)
        field.typeText("1234\n")
    }
}
