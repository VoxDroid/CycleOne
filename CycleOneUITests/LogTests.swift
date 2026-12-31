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
        scroll(to: element("Log_Pain"))
        let pain = element("Log_Pain")
        pain.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.4))
            .press(forDuration: 0.05, thenDragTo: pain.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.4)))
        pain.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.4)).tap()
        wait(for: pain, toBe: "value CONTAINS '10 of 10'")
        press("Mood_calm")
        press("Energy_low")
        press("Symptom_cramps")
        press("Symptom_insomnia")
        type("36.6", into: "Log_Temperature")
        element("Log_CloseKeyboard").tap()
        press("Fluid_creamy")
        press("Test_negative")
        press("Pregnancy_negative")
        press("Intimacy_solo")
        step("Log_Sleep", up: true)
        step("Log_Sleep", up: true)
        step("Log_Sleep", up: false)
        see(text(containing: "7 hours"))
        type("Rainy", into: "Log_Notes")
        element("Log_CloseKeyboard").tap()
        element("Log_DoneButton").tap()

        open(.calendar)
        for words in [
            "Flow: Light", "10 of 10, severe", "Calm", "Energy: Low", "Cramps", "36.60", "Creamy",
            "Ovulation test: Negative", "Pregnancy test: Negative", "Solo", "7 hours", "Rainy",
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
        for isTakenBack in [true, false] {
            press("Log_DeleteButton")
            see(app.alerts.firstMatch).buttons["Delete"].tap()
            // The offer to take it back is only there for a few seconds.
            if isTakenBack { see(element("Undo")).tap() }
            press("Today_LogButton")
            see(element("Log_DoneButton"))
            XCTAssertEqual(isSelected("Mood_happy"), isTakenBack)
            XCTAssertEqual(element("Log_DeleteButton").exists, isTakenBack)
        }
    }

    func testMovingToTheDayBefore() {
        openToday()
        XCTAssertFalse(isEnabled("Log_Next"))
        let today = element("Log_Title").label
        element("Log_Previous").tap()
        wait(for: element("Log_Title"), toBe: "label != '\(today)'")
        XCTAssertFalse(isSelected("Mood_happy"))
        press("Mood_calm")
        element("Log_Next").tap()
        wait(for: element("Log_Title"), toBe: "label == '\(today)'")
        XCTAssertTrue(isSelected("Mood_happy"))
        // The day that was left has been saved on the way.
        element("Log_Previous").tap()
        wait(for: element("Mood_calm"), toBe: "isSelected == true")
    }

    /// Nobody should have to find a switch in Settings to log something once.
    func testPartsThatAreSwitchedOffAreOnePressAway() {
        openToday("-ui-testing-empty")
        XCTAssertFalse(element("Log_Sleep").exists)
        press("Log_Show_sleep")
        see(element("Log_Sleep"))
        XCTAssertFalse(element("Log_Show_sleep").exists)
        press("Log_Show_temperature")
        type("37.2", into: "Log_Temperature")
        flip("Log_IgnoreTemperature")
        element("Log_DoneButton").tap()
        press("Today_LogButton")
        scroll(to: element("Log_Temperature"))
        XCTAssertEqual(element("Log_IgnoreTemperature").value as? String, "1")
    }

    func testAnImpossibleTemperatureIsNotSaved() {
        openToday("-ui-testing-all-sections", "-ui-testing-empty")
        type("98", into: "Log_Temperature")
        see(text(containing: "doesn't look like a body temperature"))
        element("Log_DoneButton").tap()
        press("Today_LogButton")
        see(element("Log_DoneButton"))
        scroll(to: element("Log_Temperature"))
        XCTAssertFalse(element("Log_Temperature").value as? String == "98")
    }

    func testAddingASymptomOfYourOwn() {
        openToday()
        press("Log_AddSymptom")
        see(app.alerts.firstMatch).buttons["Cancel"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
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
        press("Energy_low")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        // Started again with what the last run left behind.
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-keep"]
        app.launch()
        see(element("Today_LogButton"), timeout: 30)
        wait(for: element("Mood_sad"), toBe: "isSelected == true")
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
