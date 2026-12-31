//
//  InsightScreenTests.swift
//  CycleOneTests
//

@testable import CycleOne
import SwiftUI
import XCTest

/// The sentences on the Insights and Settings pages.
@MainActor
final class InsightScreenTests: XCTestCase {
    private var world = TestWorld()
    private let today = TestWorld.today

    override func setUp() async throws {
        world = TestWorld()
    }

    // MARK: Insights

    func testAveragesExplainThemselves() {
        func basis(_ used: [Int], skipped: [Int] = []) -> String {
            var statistics = CycleStatistics()
            statistics.usedLengths = used
            statistics.skippedLengths = skipped
            return AverageSummary.basis(for: statistics)
        }
        XCTAssertTrue(basis([]).hasPrefix("These are starting values."))
        XCTAssertEqual(basis([29]), "Based on one cycle so far.")
        XCTAssertEqual(basis([29, 29]), "Based on your last 2 cycles. They were all the same length.")
        XCTAssertEqual(
            basis([24, 28, 40], skipped: [70]),
            "Based on your last 3 cycles. They ran from 24 to 40 days. That's a wide spread, so the estimates are "
                + "less certain. One much longer gap was left out, since a period may not have been logged."
        )
    }

    func testChartLabels() {
        XCTAssertEqual(CycleLengthChart.monthName(for: "2026-02-10"), "Feb")
        XCTAssertEqual(CycleLengthChart.monthName(for: nil), "")
        let pattern = SymptomPattern(id: "acne", count: 1, frequencyByDay: [], cyclesWithIt: 1, usualDays: 4 ... 4)
        XCTAssertEqual(SymptomPatternSection.usualDays(pattern), "Day 4")
        let vague = SymptomPattern(id: "acne", count: 3, frequencyByDay: [], cyclesWithIt: 2, usualDays: nil)
        XCTAssertEqual(SymptomPatternSection.usualDays(vague), "Logged: 3 days")
        let wide = SymptomPattern(id: "acne", count: 1, frequencyByDay: [], cyclesWithIt: 1, usualDays: 4 ... 6)
        XCTAssertEqual(SymptomPatternSection.usualDays(wide), "Days 4 to 6")
    }

    func testTheWeeksUnderAChart() {
        XCTAssertEqual(CycleAxis.marks(through: 30), [1, 7, 14, 21, 28])
        XCTAssertEqual(CycleAxis.marks(through: 3), [1, 7])
    }

    func testOnlyCyclesWithReadingsGetAChart() {
        world.logPeriods(startingDaysAgo: [58, 30, 2])
        for daysAgo in [50, 49, 48, 20, 19] {
            world.log(daysAgo: daysAgo) { $0.temperature = 36.5 }
        }
        let cycles = TemperatureSection.cycles(with: world.store.entries, cycles: world.store.cycles)
        XCTAssertEqual(cycles.map(\.start), [today - 58])
        XCTAssertEqual(
            TemperatureSection.readings(in: cycles[0], entries: world.store.entries).map(\.day),
            [today - 50, today - 49, today - 48]
        )
        XCTAssertEqual(TemperaturePoint(day: 4, celsius: 36, isIgnored: false).id, 4)
    }

    func testCyclesAreReadOut() throws {
        world.logPeriods(startingDaysAgo: [142, 114, 58, 30, 2])
        func spoken(_ index: Int) -> String {
            CycleRow.spokenText(for: world.store.cycles[index], in: world.store)
        }
        XCTAssertEqual(spoken(4), "Jun 13, 2026, Current cycle, Period: 5 days")
        XCTAssertEqual(spoken(3), "May 16, 2026, 28 days, Period: 5 days")
        XCTAssertEqual(CycleDetailView.suspectedGap(world.store.cycles[1], in: world.store), 28)
        XCTAssertNil(CycleDetailView.suspectedGap(world.store.cycles[2], in: world.store))
        try world.store.setExcluded(true, cycle: XCTUnwrap(world.store.cycles.first))
        XCTAssertTrue(spoken(0).hasSuffix("Left out of averages"))
        world.store.setSituation(.pregnant, from: today - 1)
        XCTAssertTrue(spoken(4).hasSuffix("No estimates in this stretch"))
        XCTAssertEqual(CycleRibbon.shownDays(of: world.store.cycles[3], today: today), 28)
        XCTAssertEqual(CycleRibbon.shownDays(of: world.store.cycles[4], today: today), 5)
        XCTAssertEqual(CycleRibbon.shownDays(of: world.store.cycles[4], today: today + 9), 12)
    }

    func testTheNextPeriodInWords() {
        XCTAssertEqual(UpcomingList.periodText(world.store.forecast), "")
        world.logPeriods(startingDaysAgo: [38, 10])
        XCTAssertEqual(UpcomingList.periodText(world.store.forecast), "Jun 29 – Jul 7")
        world.store.refreshToday(today + 30)
        XCTAssertEqual(UpcomingList.periodText(world.store.forecast), "Around Jul 3")
        XCTAssertEqual(
            Set([OvulationBasis.calendar, .ovulationTest, .temperature].map(UpcomingList.ovulationTitle)).count, 3
        )
    }

    func testSearchLooksInNotesAndSymptoms() {
        world.log(daysAgo: 1) { $0.notes = "Long walk by the river" }
        world.log(daysAgo: 2) { $0.symptoms = ["migraine"] }
        world.log(daysAgo: 3) { $0.pain = 2 }
        func days(_ query: String) -> [CalendarDay] {
            JournalView.results(for: query, in: world.store).map(\.day)
        }
        XCTAssertEqual(days("  "), [today - 1, today - 2, today - 3])
        XCTAssertEqual(days("RIVER"), [today - 1])
        XCTAssertEqual(days("migr"), [today - 2])
        XCTAssertEqual(days("sea"), [])
    }

    func testComparingTwoCycles() {
        world.logPeriods(startingDaysAgo: [59, 30, 2])
        world.log(daysAgo: 59) { entry in
            entry.pain = 6
            entry.symptoms = ["cramps", "acne"]
        }
        world.log(daysAgo: 58) { $0.symptoms = ["cramps"] }
        let cycles = world.store.completedCycles
        XCTAssertEqual(CompareView.rows(cycles[0], cycles[1], in: world.store), [
            ComparedFact(label: "Cycle", first: "29 days", second: "28 days", difference: "1 day shorter"),
            ComparedFact(label: "Period", first: "5 days", second: "5 days", difference: "Same"),
            ComparedFact(label: "Worst pain", first: "6/10", second: "Not logged"),
            ComparedFact(label: "Symptoms", first: "Cramps\nAcne", second: "–"),
        ])
        XCTAssertEqual(CompareView.difference(from: 28, to: 31), "3 days longer")
    }

    // MARK: Settings

    func testTimesOfDay() {
        XCTAssertEqual(TimeRow.minutes(from: TimeRow.date(from: 13 * 60 + 37)), 13 * 60 + 37)
        var pill = MedicationItem(id: UUID(), name: "Iron", hour: 9, minute: 30)
        XCTAssertTrue(MedicationSettingsView.time(of: pill).contains("9:30"))
        pill.isReminderOn = false
        XCTAssertEqual(MedicationSettingsView.time(of: pill), "No reminder")
    }

    // MARK: Trouble

    func testRecoveryWords() {
        let folder = URL(fileURLWithPath: "/kept")
        let fresh = PersistenceController.State.startedFresh(keptAt: folder)
        XCTAssertTrue(RecoveryView.text(for: fresh).contains("was not deleted"))
        let unavailable = PersistenceController.State.unavailable("Disk says no")
        XCTAssertTrue(RecoveryView.text(for: unavailable).hasSuffix("Disk says no"))
    }

    // MARK: Layout

    func testWrapping() {
        let sizes = [CGSize(width: 40, height: 20), CGSize(width: 50, height: 30), CGSize(width: 60, height: 10)]
        let result = WrapLayout(spacing: 10).arrange(sizes, width: 100)
        XCTAssertEqual(result.frames.map(\.origin), [
            CGPoint(x: 0, y: 0), CGPoint(x: 50, y: 0), CGPoint(x: 0, y: 40),
        ])
        XCTAssertEqual(result.size, CGSize(width: 100, height: 50))
        XCTAssertEqual(WrapLayout().arrange([], width: 100).size, .zero)
    }
}
