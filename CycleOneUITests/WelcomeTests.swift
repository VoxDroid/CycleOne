//
//  WelcomeTests.swift
//  CycleOneUITests
//

import XCTest

/// The first minute with the app.
@MainActor
final class WelcomeTests: AppTestCase {
    private func start() {
        launch("-ui-testing-welcome")
        see(element("Welcome_Next"), timeout: 30)
    }

    func testTheFirstMinuteLeadsToAnEstimate() {
        start()
        element("Welcome_Next").tap()
        see(element("Situation_tracking"))
        XCTAssertTrue(isSelected("Situation_tracking"))
        element("Welcome_Next").tap()
        see(element("Welcome_Skip"))
        XCTAssertFalse(isEnabled("Welcome_Next"), "Without a day there's nothing to go on with")
        element("Calendar_Previous").tap()
        element("Calendar_Next").tap()
        press("Day_\(day(0))")
        XCTAssertTrue(isSelected("Day_\(day(0))"))
        scroll(to: app.buttons["Increment"].firstMatch)
        app.buttons["Increment"].firstMatch.tap()
        see(text(containing: "6 days"))
        element("Welcome_Next").tap()
        see(text(containing: "prevent a pregnancy"))
        // Going back keeps the answers.
        element("Welcome_Back").tap()
        see(element("Welcome_Skip"))
        XCTAssertTrue(isSelected("Day_\(day(0))"))
        element("Welcome_Next").tap()
        press("Welcome_BirthControl")
        see(element("Method_none"))
        element("Welcome_SourceDone").tap()
        flip("Welcome_Fertility")
        element("Welcome_Next").tap()

        XCTAssertTrue(dial.contains("Day 1 of your period"), dial)
        see(element("Today_FirstGuess"))
        // Only today was logged, since the rest of the period is still to come.
        XCTAssertTrue(isSelected("Flow_medium"))
        XCTAssertFalse(element("Today_FertileWindow").exists)
        XCTAssertFalse(element("Undo").exists)
    }

    func testSkippingTheQuestionsAndMarkingAPeriodLater() {
        start()
        element("Welcome_Next").tap()
        see(element("Situation_conceiving")).tap()
        element("Welcome_Next").tap()
        see(element("Welcome_Skip")).tap()
        see(element("Welcome_Fertility"))
        element("Welcome_Next").tap()

        see(element("Today_PickDays")).tap()
        XCTAssertFalse(isEnabled("PeriodPicker_Save"))
        press("Day_\(day(0))")
        press("Day_\(day(0))")
        press("Day_\(day(0))")
        element("PeriodPicker_Save").tap()
        XCTAssertTrue(dial.contains("Day 1"), dial)
        // Someone who wants to conceive gets the signs of ovulation in the log.
        press("Today_LogButton")
        see(element("Log_DoneButton"))
        scroll(to: element("Test_positive"))
    }

    func testAPregnancySkipsWhatMakesNoSense() {
        start()
        element("Welcome_Next").tap()
        see(element("Situation_pregnant")).tap()
        element("Welcome_Next").tap()
        see(element("Welcome_Skip")).tap()
        // Without a date there's nothing to count, and the app doesn't make one up.
        see(element("Today_Paused"))
        XCTAssertFalse(element("CycleDial").exists)
        element("Today_ChangeSituation").tap()
        press("Situation_pregnant")
        see(element("Situation_Due"))
        press("Situation_Save")
        see(element("Today_Pregnancy"))
    }

    func testAfterABirthThereIsNothingToAsk() {
        start()
        element("Welcome_Next").tap()
        see(element("Situation_postpartum")).tap()
        element("Welcome_Next").tap()
        see(element("Today_Paused"))
    }

    func testComingWithALog() {
        start()
        press("Welcome_Restore")
        see(element("Backup_Choose"))
        element("Welcome_SourceDone").tap()
        press("Welcome_Import")
        see(element("Import_Choose"))
        element("Welcome_SourceDone").tap()
        // Nothing was brought in, so the welcome goes on.
        see(element("Welcome_Next"))
    }
}
