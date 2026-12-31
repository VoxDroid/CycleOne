//
//  DataPagesTests.swift
//  CycleOneUITests
//

import XCTest

/// Backups, exports, imports and the pages to read.
@MainActor
final class DataPagesTests: AppTestCase {
    override func setUp() async throws {
        try await super.setUp()
        launch()
        see(element("CycleDial"), timeout: 30)
        open(.settings)
        see(element("Settings_Cycle"))
    }

    // MARK: Data

    func testMakingABackup() {
        press("Settings_Backup")
        flip("Backup_Remind")
        allowNotifications()
        type("secret1", into: "Backup_Password")
        see(element("Backup_Mismatch"))
        XCTAssertFalse(isEnabled("Backup_Make"))
        type("23", into: "Backup_Password")
        type("secret123", into: "Backup_Repeat")
        XCTAssertFalse(element("Backup_Mismatch").exists)
        press("Backup_Make")
        closeShareSheet()
        // Nothing was saved from the share sheet, so there is no backup yet.
        XCTAssertTrue(see(element("Backup_Last")).label.contains("None yet"))
        press("Backup_Choose")
        closeFilePicker()
    }

    private func closeFilePicker() {
        let cancel = app.buttons["Cancel"].firstMatch
        see(cancel, timeout: 20).tap()
    }

    func testImporting() {
        press("Settings_Import")
        press("Import_Choose")
        closeFilePicker()
        scroll(to: text(containing: "Export All Health Data"))
    }

    func testAddingWhatAnImportFound() {
        launch("-ui-testing-import")
        see(element("CycleDial"), timeout: 30)
        open(.settings)
        press("Settings_Import")
        see(text(containing: "sex: partner"))
        press("Import_Add")
        scroll(to: text(containing: "2 days added"))
        XCTAssertFalse(element("Import_Add").exists)
    }

    func testRestoringABackup() {
        for keepsMine in [true, false] {
            launch("-ui-testing-restore")
            see(element("CycleDial"), timeout: 30)
            open(.settings)
            press("Settings_Backup")
            type("secret123", into: "Backup_RestorePassword")
            press("Backup_Open")
            see(element("Backup_Summary"), timeout: 30)
            press(keepsMine ? "Backup_RestoreMissing" : "Backup_Restore")
            see(app.alerts.firstMatch).buttons["OK"].tap()
            open(.today)
            XCTAssertEqual(isSelected("Mood_sad"), !keepsMine)
        }
    }

    func testExporting() {
        press("Settings_Export")
        press("Export_CSV")
        closeShareSheet()
        flip("Export_Fertile")
        press("Export_Calendar")
        closeShareSheet()
    }

    /// Databases that couldn't be opened are kept until their owner decides.
    func testOldFiles() {
        launch("-ui-testing-kept")
        see(element("CycleDial"), timeout: 30)
        open(.settings)
        press("Settings_Kept")
        press("Kept_Share")
        closeShareSheet()
        press("Kept_Delete")
        see(app.alerts.firstMatch).buttons["Cancel"].tap()
        press("Kept_Delete")
        see(app.alerts.firstMatch).buttons["Delete"].tap()
        XCTAssertTrue(element("Kept_Delete").waitForNonExistence(timeout: 5))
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
