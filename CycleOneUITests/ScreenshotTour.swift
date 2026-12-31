//
//  ScreenshotTour.swift
//  CycleOneUITests
//

import XCTest

/// Walks through every screen and keeps a picture of each, to look at the design on a real simulator.
@MainActor
final class ScreenshotTour: AppTestCase {
    private static let largeText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]

    private func start(_ options: [String]) {
        continueAfterFailure = true
        app.launchArguments = ["-ui-testing", "-ui-testing-all-sections"] + options
        app.launch()
        see(element("Today_LogButton"), timeout: 40)
    }

    private func walk(_ prefix: String) {
        snap("\(prefix)-today")
        app.swipeUp()
        snap("\(prefix)-today-lower")
        app.swipeUp()
        snap("\(prefix)-today-lowest")

        press("Today_LogButton")
        see(element("Log_DoneButton"))
        snap("\(prefix)-log")
        app.swipeUp()
        snap("\(prefix)-log-lower")
        app.swipeUp()
        snap("\(prefix)-log-lowest")
        element("Log_DoneButton").tap()

        open(.calendar)
        see(element("Calendar_Month"))
        snap("\(prefix)-calendar")
        app.swipeUp()
        snap("\(prefix)-calendar-lower")
        element("Calendar_EditPeriod").tap()
        see(element("PeriodPicker_Cancel"))
        snap("\(prefix)-period-picker")
        element("PeriodPicker_Cancel").tap()
        element("Calendar_Year").tap()
        see(element("Year_Title"))
        snap("\(prefix)-year")

        open(.insights)
        see(element("Insights_Basis"))
        snap("\(prefix)-insights")
        app.swipeUp()
        snap("\(prefix)-insights-lower")
        app.swipeUp()
        snap("\(prefix)-insights-lowest")

        open(.settings)
        see(element("Settings_Cycle"))
        snap("\(prefix)-settings")
        app.swipeUp()
        snap("\(prefix)-settings-lower")
        app.swipeUp()
        snap("\(prefix)-settings-lowest")
    }

    private func pages(_ prefix: String) {
        open(.insights)
        for page in ["History", "Journal", "Compare", "Report"] {
            press("Insights_\(page)")
            sleep(1)
            snap("\(prefix)-\(page.lowercased())")
            goBack()
        }
        press("Insights_History")
        press("History_\(day(-11))")
        see(element("Cycle_Exclude"))
        snap("\(prefix)-cycle")

        open(.settings)
        for page in [
            "Situation", "Cycle", "BirthControl", "Sections", "Symptoms", "Medications", "Reminders", "Backup",
            "Import", "Export", "Help", "Sources", "PrivacyPolicy", "About",
        ] {
            press("Settings_\(page)")
            if page == "PrivacyPolicy" { see(app.webViews.staticTexts.firstMatch, timeout: 20) }
            sleep(1)
            snap("\(prefix)-\(page.lowercased())")
            goBack()
        }
    }

    func testLight() {
        start([])
        walk("light")
        pages("light")
    }

    func testDark() {
        start(["-ui-testing-theme", "Dark"])
        walk("dark")
        pages("dark")
    }

    func testIconOnTheHomeScreen() {
        start([])
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for (name, look) in [("light", XCUIDevice.Appearance.light), ("dark", .dark)] {
            XCUIDevice.shared.appearance = look
            XCUIDevice.shared.press(.home)
            sleep(2)
            snap("\(name)-home")
            home.swipeLeft()
            sleep(2)
            snap("\(name)-home-next")
        }
        XCUIDevice.shared.appearance = .light
    }

    func testSituations() {
        for look in ["Light", "Dark"] {
            for situation in ["pregnant", "postpartum", "conceiving"] {
                // Fertile days are hidden with the pill, and they're what this page is about when trying to conceive.
                let method = situation == "conceiving" ? "none" : "pill"
                start(["-ui-testing-theme", look, "-ui-testing-situation", situation, "-ui-testing-method", method])
                snap("\(look.lowercased())-\(situation)")
            }
        }
    }

    func testLargeText() {
        start(Self.largeText)
        walk("large")
    }

    func testJapanese() {
        start(["-ui-testing-language", "ja"])
        walk("ja")
    }

    func testFilipino() {
        start(["-ui-testing-language", "fil"])
        walk("fil")
    }

    func testWelcome() {
        launch("-ui-testing-welcome")
        see(element("Welcome_Next"), timeout: 40)
        snap("welcome-1")
        element("Welcome_Next").tap()
        see(element("Situation_tracking"))
        snap("welcome-2")
        element("Welcome_Next").tap()
        see(element("Welcome_Skip"))
        snap("welcome-3")
        element("Welcome_Skip").tap()
        see(element("Welcome_Fertility"))
        snap("welcome-4")
        element("Welcome_Next").tap()
        see(element("Today_PickDays"))
        snap("today-empty")
    }
}
