//
//  LogTests.swift
//  CycleOneUITests
//

import XCTest

@MainActor
final class LogTests: AppTestCase {
    private func openToday(_ options: String...) {
        app.launchArguments = ["-ui-testing"] + options
        app.launch()
        see(element("Today_LogButton"), timeout: 30)
        press("Today_LogButton")
        see(element("Log_DoneButton"))
    }

    func testEverythingLoggedIsThereAgain() {
        openToday("-ui-testing-all-sections", "-ui-testing-empty")
        press("Flow_light")
        scroll(to: app.sliders["Log_PainSlider"])
        app.sliders["Log_PainSlider"].adjust(toNormalizedSliderPosition: 1)
        press("Mood_calm")
        press("Energy_low")
        press("Symptom_cramps")
        press("Symptom_insomnia")
        type("36.6", into: "Log_Temperature")
        app.swipeUp()
        press("Fluid_creamy")
        press("Test_negative")
        press("Intimacy_solo")
        step("Log_Sleep", up: true)
        step("Log_Sleep", up: true)
        step("Log_Sleep", up: false)
        see(text(containing: "7 hours"))
        type("Rainy", into: "Log_Notes")
        element("Log_DoneButton").tap()

        open(.calendar)
        for words in [
            "Light", "10 of 10, severe", "Calm", "Low", "Cramps", "36.60", "Creamy", "Negative", "Solo", "7 hours",
            "Rainy",
        ] {
            let found = text(containing: words)
            scroll(to: found)
        }

        press("Calendar_LogButton")
        see(element("Log_DoneButton"))
        XCTAssertTrue(isSelected("Flow_light"))
        press("Mood_calm")
        XCTAssertFalse(isSelected("Mood_calm"))
    }

    func testDeletingADay() {
        openToday()
        press("Log_DeleteButton")
        see(app.alerts.firstMatch).buttons["Cancel"].tap()
        press("Log_DeleteButton")
        see(app.alerts.firstMatch).buttons["Delete"].tap()
        see(element("Today_LogButton"))
        press("Today_LogButton")
        see(element("Log_DoneButton"))
        XCTAssertFalse(isSelected("Mood_happy"))
        XCTAssertFalse(element("Log_DeleteButton").exists)
    }

    func testAnImpossibleTemperatureIsNotSaved() {
        openToday("-ui-testing-all-sections", "-ui-testing-empty")
        type("98", into: "Log_Temperature")
        see(text(containing: "doesn't look like a body temperature"))
        element("Log_DoneButton").tap()
        press("Today_LogButton")
        scroll(to: element("Log_Temperature"))
        XCTAssertFalse(element("Log_Temperature").value as? String == "98")
    }

    func testAddingASymptomOfYourOwn() {
        openToday()
        press("Log_AddSymptom")
        see(app.alerts.firstMatch).buttons["Cancel"].tap()
        press("Log_AddSymptom")
        let field = see(app.alerts.textFields.firstMatch)
        field.typeText("Cold feet")
        app.alerts.buttons["Add"].tap()
        let chip = see(app.buttons["Cold feet"].firstMatch)
        XCTAssertTrue(chip.isSelected)
    }

    func testLongNotesShowHowMuchRoomIsLeft() {
        openToday("-ui-testing-empty")
        type(String(repeating: "word ", count: 82), into: "Log_Notes")
        see(text(containing: "/500"))
    }

    func testWhatIsTypedSurvivesLeavingTheApp() {
        openToday("-ui-testing-empty")
        press("Mood_sad")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        // Started again without the setup, so the store is the one the app left behind.
        app.terminate()
        app.launchArguments = []
        app.launch()
        press("Today_LogButton")
        see(element("Log_DoneButton"))
        scroll(to: element("Mood_sad"))
        XCTAssertTrue(isSelected("Mood_sad"))
    }

    func testLargeTextKeepsEveryFlowLevelInReach() {
        app.launchArguments = [
            "-ui-testing", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()
        see(element("Today_LogButton"), timeout: 30)
        press("Flow_heavy")
        XCTAssertTrue(isSelected("Flow_heavy"))
    }
}
