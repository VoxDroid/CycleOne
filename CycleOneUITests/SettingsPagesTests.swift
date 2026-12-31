//
//  SettingsPagesTests.swift
//  CycleOneUITests
//

import XCTest

@MainActor
final class SettingsPagesTests: AppTestCase {
    override func setUp() async throws {
        try await super.setUp()
        launch()
        see(element("CycleDial"), timeout: 30)
        open(.settings)
        see(element("Settings_Cycle"))
    }

    // MARK: Tracking

    func testTurningEstimatesOff() {
        press("Settings_Cycle")
        step("Cycle_Length", up: true)
        see(text(containing: "29 days"))
        step("Cycle_Luteal", up: false)
        see(text(containing: "13 days"))
        flip("Cycle_Fertility")
        flip("Cycle_Predictions")
        XCTAssertFalse(element("Cycle_Fertility").exists)
        open(.today)
        XCTAssertFalse(dial.contains("likely"), dial)
        open(.calendar)
        see(element("CalendarLegend"))
        XCTAssertFalse(text(containing: "Likely period").exists)
    }

    func testSayingWhatTheAppIsFor() {
        press("Settings_Situation")
        press("Situation_perimenopause")
        press("Situation_tracking")
        XCTAssertFalse(element("Situation_Save").exists)
        press("Situation_conceiving")
        press("Situation_Save")
        XCTAssertTrue(isSelected("Situation_conceiving"))
        open(.today)
        scroll(to: text(containing: "Your best days"))
        open(.settings)
        press("Situation_no_periods")
        press("Situation_Save")
        open(.today)
        see(element("Today_Paused"))
    }

    func testBirthControl() {
        press("Settings_BirthControl")
        XCTAssertTrue(isSelected("Method_none"))
        press("Method_pill")
        pick("No break", in: "Method_Rhythm")
        press("Method_Save")
        allowNotifications()
        flip("Method_Remind")
        flip("Method_Remind")
        press("Method_implant")
        flip("Method_HasReplaceDay")
        scroll(to: element("Method_ReplaceDay"))
        press("Method_Save")
        XCTAssertTrue(isSelected("Method_implant"))
        press("Method_ring")
        press("Method_implant")
        XCTAssertFalse(element("Method_Save").exists, "Back to the saved one, nothing has changed")
        press("Method_none")
        see(app.alerts.firstMatch).buttons["Cancel"].tap()
        XCTAssertTrue(isSelected("Method_implant"))
        press("Method_none")
        see(app.alerts.firstMatch).buttons["Stop"].tap()
        XCTAssertTrue(isSelected("Method_none"))
        scroll(to: text(containing: "Used before"))
    }

    func testChoosingWhatToLog() {
        press("Settings_Sections")
        flip("Section_mood")
        flip("Section_sleep")
        scroll(to: app.buttons["°F"].firstMatch)
        app.buttons["°F"].firstMatch.tap()
        open(.today)
        press("Today_LogButton")
        see(element("Log_DoneButton"))
        scroll(to: app.buttons["Log_Sleep-Increment"])
        // Day 12 of the sample log has a mood and a temperature, so both still show.
        XCTAssertTrue(element("Mood_happy").exists)
    }

    func testYourOwnSymptoms() {
        press("Settings_Symptoms")
        XCTAssertFalse(isEnabled("Symptom_Add"))
        type("Cold feet", into: "Symptom_Name")
        pick("Digestion", in: "Symptom_Category")
        press("Symptom_Add")
        let row = see(app.staticTexts["Cold feet"].firstMatch)
        row.swipeLeft()
        see(app.buttons["Delete"].firstMatch).tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    }

    func testMedication() {
        press("Settings_Medications")
        press("Medication_Add")
        see(element("Medication_Cancel")).tap()
        press("Medication_Add")
        XCTAssertFalse(isEnabled("Medication_Save"))
        type("Zinc", into: "Medication_Name")
        type("10 mg", into: "Medication_Detail")
        flip("Medication_Remind")
        element("Medication_Save").tap()
        see(element("MedicationRow_Zinc"))
        see(text(containing: "No reminder"))

        press("MedicationRow_Zinc")
        flip("Medication_Remind")
        element("Medication_Save").tap()
        allowNotifications()
        XCTAssertTrue(text(containing: "No reminder").waitForNonExistence(timeout: 5))

        element("MedicationRow_Zinc").swipeLeft()
        see(app.buttons["Delete"].firstMatch).tap()
        XCTAssertTrue(element("MedicationRow_Zinc").waitForNonExistence(timeout: 5))
    }

    func testNotificationsThatWereRefused() {
        launch("-ui-testing-denied")
        see(element("CycleDial"), timeout: 30)
        open(.settings)
        press("Settings_Reminders")
        see(element("Reminders_Denied"))
        flip("Reminders_Log")
        press("Reminders_OpenSettings")
        XCTAssertTrue(XCUIApplication(bundleIdentifier: "com.apple.Preferences").wait(
            for: .runningForeground,
            timeout: 20
        ))
        app.activate()
        see(element("Reminders_Denied"))
    }

    func testReminders() {
        press("Settings_Reminders")
        flip("Reminders_Period")
        allowNotifications()
        pick("3 days", in: "Reminders_DaysBefore")
        flip("Reminders_Fertile")
        flip("Reminders_Late")
        flip("Reminders_Log")
        see(element("Reminders_LogTime"))
        flip("Reminders_Discreet")
        flip("Reminders_Log")
        XCTAssertFalse(element("Reminders_LogTime").exists)
        goBack()

        press("Settings_Cycle")
        flip("Cycle_Predictions")
        goBack()
        press("Settings_Reminders")
        scroll(to: text(containing: "stimates"))
    }

    // MARK: Look

    func testThemeAccentAndPrivacySwitches() {
        flip("Settings_DiscreetWidget")
        pick("Dark", in: "Settings_Theme")
        press("Settings_Accent_Ocean")
        XCTAssertTrue(isSelected("Settings_Accent_Ocean"))
        XCTAssertFalse(isSelected("Settings_Accent_Ink"))
    }

    func testTheLockAsksAboutTheWidgetToo() {
        flip("Settings_AppLock")
        see(app.alerts.firstMatch).buttons["Leave widgets as they are"].tap()
        flip("Settings_AppLock")
        flip("Settings_AppLock")
        see(app.alerts.firstMatch).buttons["Widgets show only the ring"].tap()
        XCTAssertEqual(app.switches["Settings_DiscreetWidget"].firstMatch.value as? String, "1")
        // From here on there's nothing left to suggest.
        flip("Settings_AppLock")
        flip("Settings_AppLock")
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 2))
    }

    func testTheLanguageChangesStraightAway() {
        pick("日本語", in: "Settings_Language")
        see(app.tabBars.buttons["カレンダー"])
    }
}
