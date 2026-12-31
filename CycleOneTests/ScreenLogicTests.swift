//
//  ScreenLogicTests.swift
//  CycleOneTests
//

@testable import CycleOne
import SwiftUI
import XCTest

/// The sentences and small calculations inside the screens.
@MainActor
final class ScreenLogicTests: XCTestCase {
    private var world = TestWorld()
    private let today = TestWorld.today

    override func setUp() async throws {
        world = TestWorld()
    }

    // MARK: Dial

    func testPointsOnTheDial() {
        XCTAssertEqual(CycleDial.fraction(of: CGPoint(x: 100, y: 0), size: 200), 0, accuracy: 0.001)
        XCTAssertEqual(CycleDial.fraction(of: CGPoint(x: 200, y: 100), size: 200), 0.25, accuracy: 0.001)
        XCTAssertEqual(CycleDial.fraction(of: CGPoint(x: 100, y: 200), size: 200), 0.5, accuracy: 0.001)
        XCTAssertEqual(CycleDial.fraction(of: CGPoint(x: 0, y: 100), size: 200), 0.75, accuracy: 0.001)
    }

    func testSteppingRoundTheDial() {
        XCTAssertEqual(CycleDial.stepped(from: 10, direction: .increment, length: 28, today: 10), 11)
        XCTAssertNil(CycleDial.stepped(from: 11, direction: .decrement, length: 28, today: 10))
        XCTAssertEqual(CycleDial.stepped(from: 0, direction: .decrement, length: 28, today: 10), 0)
        XCTAssertEqual(CycleDial.stepped(from: 27, direction: .increment, length: 28, today: 10), 27)
        // A late period can be stepped back from.
        XCTAssertEqual(CycleDial.stepped(from: 31, direction: .decrement, length: 28, today: 31), 30)
    }

    private final class Pointer {
        var offset: Int?
    }

    /// What swiping up and down on the dial does with VoiceOver on.
    func testVoiceOverMovesTheDial() throws {
        world.logPeriods(startingDaysAgo: [38, 10])
        let pointer = Pointer()
        let dial = try CycleDial(
            store: world.store,
            cycle: XCTUnwrap(world.store.currentCycle),
            ring: XCTUnwrap(CycleSummary.ring(for: world.store)),
            lookedAt: Binding { pointer.offset } set: { pointer.offset = $0 }
        )
        dial.step(.increment)
        XCTAssertEqual(pointer.offset, 11)
        dial.step(.decrement)
        XCTAssertNil(pointer.offset)
        dial.step(.decrement)
        XCTAssertEqual(pointer.offset, 9)
    }

    func testTheDialSaysWhereADayIs() throws {
        world.logPeriods(startingDaysAgo: [38, 10])
        let cycle = try XCTUnwrap(world.store.currentCycle)
        XCTAssertEqual(
            CycleDial.spokenText(for: today, in: world.store, cycle: cycle),
            "Monday, June 15, Day 11, Follicular phase, Period likely in 18 days"
        )
        XCTAssertEqual(
            CycleDial.spokenText(for: cycle.start, in: world.store, cycle: cycle),
            "Friday, June 5, Day 1, Period, Day 1 of your period"
        )
    }

    // MARK: Calendar

    func testDayMarks() {
        world.logPeriods(startingDaysAgo: [38, 10])
        world.log(daysAgo: 10) { $0.flow = .heavy }
        world.log(daysAgo: 9) { $0.notes = "x" }
        world.log(daysAgo: 4) { $0.flow = .spotting }

        let heavy = DayMark(day: today - 10, store: world.store)
        XCTAssertEqual(heavy.fill, .period)
        XCTAssertEqual(heavy.flowDots, 3)
        XCTAssertFalse(heavy.hasOtherEntries)
        XCTAssertEqual(heavy.spokenText, "Period")
        XCTAssertEqual(DayMark(day: today - 9, store: world.store).spokenText, "Period, Something logged")

        let spotting = DayMark(day: today - 4, store: world.store)
        XCTAssertEqual(spotting.fill, .none)
        XCTAssertEqual(spotting.spokenText, "Something logged")

        XCTAssertEqual(DayMark(day: today + 18, store: world.store).spokenText, "Likely period")
        XCTAssertEqual(DayMark(day: today + 4, store: world.store).spokenText, "Fertile window, Likely ovulation")
        XCTAssertEqual(DayMark(day: today - 20, store: world.store), DayMark(isPeriod: false))
        XCTAssertEqual(DayMark(isPeriod: true).fill, .period)
    }

    func testWhereADayIsInItsCycle() {
        world.logPeriods(startingDaysAgo: [38, 10])
        func position(_ offset: Int) -> String? {
            DaySummary.position(of: today + offset, in: world.store)
        }
        XCTAssertEqual(position(0), "Day 11 · follicular phase")
        XCTAssertEqual(position(-10), "Day 1 · period")
        XCTAssertEqual(position(18), "Likely period")
        // Before the first period, and after the last thing there is an estimate for.
        XCTAssertNil(position(-39))
        XCTAssertNil(position(25))
        world.settings.showsFertility = false
        XCTAssertEqual(position(0), "Day 11")
        XCTAssertEqual(position(-10), "Day 1 · period")
    }

    func testWeekdayNamesStartOnTheLocalFirstDay() {
        let monday = MonthGrid.weekdayNames(firstWeekday: 2, locale: Locale(identifier: "en"))
        XCTAssertEqual(monday.first?.short, "Mon")
        XCTAssertEqual(monday.last?.full, "Sunday")
        XCTAssertEqual(MonthGrid.weekdayNames(firstWeekday: 1, locale: Locale(identifier: "ja")).first?.short, "日")
    }

    func testDayFactsFollowTheLog() {
        world.settings.temperatureUnit = .fahrenheit
        world.log(daysAgo: 0) { entry in
            entry.flow = .light
            entry.pain = 5
            entry.mood = .neutral
            entry.energy = .medium
            entry.symptoms = ["cramps", "acne"]
            entry.temperature = 37
            entry.cervicalFluid = .eggWhite
            entry.ovulationTest = .positive
            entry.intimacy = .protected
            entry.sleepHours = 7.5
            entry.notes = "Hi"
        }
        let facts = DaySummary.facts(for: world.store.entry(on: today), in: world.store)
        XCTAssertEqual(facts.count, LogSection.allCases.count)
        XCTAssertEqual(facts.map(\.value), [
            "Light", "5 of 10, moderate", "Neutral", "Normal", "Acne and Cramps", "98.60 °F",
            "Like egg white", "Positive", "With protection", "7.5 hours", "Hi",
        ])
        XCTAssertEqual(
            facts.prefix(5).map(\.shortText),
            ["Flow: Light", "Pain: 5 of 10, moderate", "Neutral", "Energy: Normal", "Acne and Cramps"]
        )
        XCTAssertTrue(DaySummary.facts(for: DayEntry(day: today), in: world.store).isEmpty)
    }

    func testMonthsInTheYearViewAreRead() {
        world.logPeriods(startingDaysAgo: [10])
        XCTAssertEqual(
            SmallMonth(month: CalendarMonth(year: 2026, month: 6), store: world.store).spokenText,
            "June 2026, 5 period days"
        )
    }

    // MARK: Log

    func testPainWords() {
        XCTAssertEqual(
            [0, 1, 3, 4, 6, 7, 10].map(PainSlider.description),
            ["No pain", "1 of 10, mild", "3 of 10, mild", "4 of 10, moderate", "6 of 10, moderate",
             "7 of 10, severe", "10 of 10, severe"]
        )
    }

    func testSleepSteps() {
        XCTAssertEqual(SleepStepper.changed(nil, by: 0.5), 7)
        XCTAssertEqual(SleepStepper.changed(7, by: 0.5), 7.5)
        XCTAssertEqual(SleepStepper.changed(16, by: 0.5), 16)
        XCTAssertNil(SleepStepper.changed(0.5, by: -0.5))
    }

    func testARemovedSymptomStaysOnTheDaysThatHaveIt() throws {
        let old = try XCTUnwrap(world.store.addSymptom(named: "Old", category: .other))
        world.store.removeSymptom(id: old.id)
        XCTAssertFalse(SymptomPicker.symptoms(in: .other, from: world.store, selection: []).contains(old))
        XCTAssertTrue(SymptomPicker.symptoms(in: .other, from: world.store, selection: [old.id]).contains(old))
        XCTAssertFalse(SymptomPicker.symptoms(in: .physical, from: world.store, selection: [old.id]).contains(old))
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
        let wide = SymptomPattern(id: "acne", count: 1, frequencyByDay: [], cyclesWithIt: 1, usualDays: 4 ... 6)
        XCTAssertEqual(SymptomPatternSection.usualDays(wide), "Days 4 to 6")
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
            ComparedFact(label: "Cycle", first: "29 days", second: "28 days"),
            ComparedFact(label: "Period", first: "5 days", second: "5 days"),
            ComparedFact(label: "Most pain", first: "6/10", second: "0/10"),
            ComparedFact(label: "Symptoms", first: "Cramps, Acne", second: "–"),
        ])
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
        XCTAssertEqual(RecoveryView.files(for: fresh).map(\.path), ["/kept/CycleOne.sqlite"])

        let unavailable = PersistenceController.State.unavailable("Disk says no")
        XCTAssertTrue(RecoveryView.text(for: unavailable).hasSuffix("Disk says no"))
        XCTAssertTrue(RecoveryView.files(for: unavailable).isEmpty)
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
