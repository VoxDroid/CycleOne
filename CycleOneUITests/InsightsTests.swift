//
//  InsightsTests.swift
//  CycleOneUITests
//

import XCTest

@MainActor
final class InsightsTests: AppTestCase {
    private func openInsights(_ options: String...) {
        app.launchArguments = ["-ui-testing"] + options
        app.launch()
        see(app.tabBars.firstMatch, timeout: 30)
        open(.insights)
    }

    func testAveragesAndChartsComeFromTheLog() {
        openInsights()
        see(text(containing: "29 days"))
        XCTAssertTrue(see(element("Insights_Basis")).label.hasPrefix("Based on your last 6 cycles."))
        for title in ["Cycle by cycle", "Temperature this cycle", "When symptoms show up", "Moods you logged"] {
            scroll(to: app.staticTexts[title].firstMatch)
        }
    }

    func testNothingLoggedYet() {
        openInsights("-ui-testing-empty")
        see(text(containing: "Nothing to show yet"))
    }

    func testLeavingACycleOutOfTheAverages() {
        openInsights()
        press("Insights_History")
        press("History_\(day(-11 - 30))")
        flip("Cycle_Exclude")
        press("Entry_\(day(-11 - 30))")
        see(element("Log_DoneButton")).tap()
        goBack()
        scroll(to: text(containing: "Left out of averages"))
        goBack()
        app.swipeDown()
        app.swipeDown()
        app.swipeDown()
        XCTAssertTrue(see(element("Insights_Basis")).label.hasPrefix("Based on your last 5 cycles."))
    }

    func testSearchingTheLog() {
        openInsights()
        press("Insights_Journal")
        let field = see(app.searchFields.firstMatch)
        field.tap()
        field.typeText("hot water")
        let found = see(text(containing: "hot water bottle"))
        found.tap()
        see(element("Log_DoneButton")).tap()
        field.tap()
        field.typeText("zzz")
        see(text(containing: "Nothing found"))
    }

    func testComparingCycles() {
        openInsights()
        press("Insights_Compare")
        see(text(containing: "Most pain"))
        XCTAssertTrue(text(containing: "30 days").exists)
        press("Compare_First")
        let options = app.buttons.matching(NSPredicate(format: "label CONTAINS ', 20'"))
        see(options.element(boundBy: options.count - 1)).tap()
        press("Compare_Second")
        see(options.element(boundBy: 1)).tap()
        see(text(containing: "Most pain"))
    }

    func testMakingAReport() {
        openInsights()
        press("Insights_Report")
        see(element("Report_Share"))
        pick("Last 12", in: "Report_Count")
        flip("Report_Notes")
        XCTAssertTrue(see(element("Report_Share")).isEnabled)
    }
}
