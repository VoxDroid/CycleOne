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
        for title in [
            "Cycle by cycle",
            "Temperature",
            "When symptoms show up",
            "Average pain by cycle day",
            "Moods you logged",
        ] {
            scroll(to: app.staticTexts[title].firstMatch)
        }
    }

    func testTheMostUsefulThingComesFirst() {
        openInsights()
        let finding = see(element("Insights_Finding")).label
        XCTAssertTrue(finding.contains("of your cycles"), finding)
    }

    /// A month nobody logged shows up as one long cycle, and the app offers to fill it in.
    func testAPeriodThatWasForgotten() {
        openInsights()
        open(.calendar)
        element("Calendar_EditPeriod").tap()
        see(element("PeriodPicker_Save"))
        for offset in -41 ... -38 {
            for _ in 0 ..< 3 where !element("Day_\(day(offset))").exists { element("Calendar_Previous").tap() }
            for _ in 0 ..< 3 where !element("Day_\(day(offset))").exists { element("Calendar_Next").tap() }
            press("Day_\(day(offset))")
        }
        element("PeriodPicker_Save").tap()
        open(.insights)
        press("Insights_History")
        press("History_\(day(-70))")
        see(text(containing: "more than one cycle"))
        press("Cycle_AddMissed")
        see(element("PeriodPicker_Cancel")).tap()
        press("Cycle_ReallyLong")
        XCTAssertTrue(element("Cycle_AddMissed").waitForNonExistence(timeout: 5))
        // The period before it wasn't one, so its cycle joins the one before.
        press("Cycle_NotAPeriod")
        see(element("HistoryViewRoot"))
        XCTAssertFalse(element("History_\(day(-70))").exists)
        see(element("Undo")).tap()
        see(element("History_\(day(-70))"))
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
        see(text(containing: "Worst pain"))
        XCTAssertTrue(text(containing: "30 days").exists)
        pick(dateText(-185), in: "Compare_First")
        pick(dateText(-128), in: "Compare_Second")
        see(text(containing: "29 days"))
        see(text(containing: "31 days"))
    }

    func testMakingAReport() {
        openInsights()
        press("Insights_Report")
        see(element("Report_Share"))
        pick("Last 12", in: "Report_Count")
        flip("Report_Notes")
        press("Report_Share")
        closeShareSheet()
    }
}
