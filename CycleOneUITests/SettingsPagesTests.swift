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
        XCTAssertFalse(see(element("CycleDial")).label.contains("likely"))
        open(.calendar)
        see(element("CalendarLegend"))
        XCTAssertFalse(text(containing: "Likely period").exists)
    }

    func testChoosingWhatToLog() {
        press("Settings_Sections")
        flip("Section_mood")
        flip("Section_sleep")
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
        XCTAssertFalse(see(element("Symptom_Add")).isEnabled)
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
        XCTAssertFalse(see(element("Medication_Save")).isEnabled)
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

    private func allowNotifications() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 4) { allow.tap() }
    }

    // MARK: Look

    func testThemeAccentAndPrivacySwitches() {
        flip("Settings_DiscreetWidget")
        pick("Dark", in: "Settings_Theme")
        press("Settings_Accent_Ocean")
        XCTAssertTrue(isSelected("Settings_Accent_Ocean"))
        XCTAssertFalse(isSelected("Settings_Accent_Rose"))
    }

    func testTheLanguageChangesStraightAway() {
        pick("日本語", in: "Settings_Language")
        see(app.tabBars.buttons["カレンダー"])
    }

    // MARK: Data

    func testMakingABackup() {
        press("Settings_Backup")
        XCTAssertFalse(see(element("Backup_Make")).isEnabled)
        type("secret1", into: "Backup_Password")
        type("secret1", into: "Backup_Repeat")
        press("Backup_Make")
        see(element("Backup_Share"), timeout: 20)
        press("Backup_Choose")
        let cancel = app.buttons["Cancel"].firstMatch
        see(cancel, timeout: 20).tap()
    }

    func testExporting() {
        press("Settings_Export")
        see(element("Export_CSV"))
        flip("Export_Fertile")
        see(element("Export_Calendar"))
    }

    func testDeletingEverything() {
        press("Settings_DeleteAll")
        see(app.alerts.firstMatch).buttons["Cancel"].tap()
        press("Settings_DeleteAll")
        see(app.alerts.firstMatch).buttons["Delete everything"].tap()
        open(.today)
        see(element("Today_PickDays"))
    }

    // MARK: About

    func testPagesToRead() {
        press("Settings_Help")
        scroll(to: text(containing: "ring"))
        goBack()
        press("Settings_Sources")
        see(text(containing: "Bull"))
        goBack()
        press("Settings_PrivacyPolicy")
        // Links leave for the browser, so the app itself never goes online.
        let link = see(app.webViews.links.firstMatch, timeout: 20)
        scroll(to: link)
        link.tap()
        XCTAssertTrue(XCUIApplication(bundleIdentifier: "com.apple.mobilesafari").wait(
            for: .runningForeground,
            timeout: 20
        ))
        app.activate()
        goBack()
        press("Settings_About")
        see(text(containing: "2.0"))
    }
}
