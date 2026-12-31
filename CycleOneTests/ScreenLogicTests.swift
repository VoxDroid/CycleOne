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
            "Monday, June 15, Day 11, Fertile days, Period likely in 18 days"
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
        world.log(daysAgo: 8) { $0.flow = .light }
        world.log(daysAgo: 4) { $0.flow = .spotting }
        world.log(daysAgo: 20) { entry in
            entry.mood = .happy
            entry.pain = 3
            entry.temperature = 36.6
        }
        world.log(daysAgo: 21) { $0.pain = 0 }

        func mark(_ offset: Int) -> DayMark {
            DayMark(day: today + offset, store: world.store)
        }
        XCTAssertEqual(mark(-10).fill, .period)
        XCTAssertEqual(mark(-10).spokenText, "Period, Heavy")
        XCTAssertEqual(mark(-9).spokenText, "Period, Medium, Other entries")
        XCTAssertEqual(mark(-9).dots, [.other])
        XCTAssertEqual(mark(-8).fill, .lightPeriod)
        XCTAssertEqual(mark(-4).fill, .none)
        XCTAssertEqual(mark(-4).spokenText, "Spotting")
        XCTAssertEqual(mark(-20).dots, [.mood, .body, .fertility])
        XCTAssertEqual(Set(DayMark.Dot.allCases.map(\.id)).count, 4)
        XCTAssertTrue(mark(-21).dots.isEmpty, "No pain isn't worth a dot")
        XCTAssertEqual(mark(18).spokenText, "Likely period")
        XCTAssertEqual(mark(4).spokenText, "Fertile window, Likely ovulation")
        XCTAssertEqual(mark(-32), DayMark(isPeriod: false))
        XCTAssertEqual(DayMark(isPeriod: true).fill, .period)

        XCTAssertTrue(mark(-9).joins(mark(-8)))
        XCTAssertTrue(mark(1).joins(mark(2)))
        XCTAssertFalse(mark(1).joins(mark(18)))
        XCTAssertFalse(mark(1).joins(nil))
    }

    func testWhereADayIsInItsCycle() async {
        world.logPeriods(startingDaysAgo: [38, 10])
        func position(_ offset: Int) -> String? {
            DaySummary.position(of: today + offset, in: world.store)
        }
        XCTAssertEqual(position(-5), "Day 6 · follicular phase")
        XCTAssertEqual(position(-10), "Day 1 · period")
        XCTAssertEqual(position(4), "Day 15 · likely ovulation")
        XCTAssertEqual(position(18), "Likely period")
        // Before the first period, and after the last thing there is an estimate for.
        XCTAssertNil(position(-39))
        XCTAssertNil(position(23))
        XCTAssertEqual(position(32), "Likely ovulation")
        XCTAssertEqual(position(31), "Fertile days")
        world.settings.showsFertility = false
        await world.settle()
        XCTAssertEqual(position(0), "Day 11")
        XCTAssertEqual(position(-10), "Day 1 · period")
    }

    // MARK: Period picker

    func testOneTapFillsAUsualPeriod() {
        world.logPeriods(startingDaysAgo: [38], length: 4)
        func tap(_ day: CalendarDay, _ changes: [CalendarDay: Bool] = [:]) -> [CalendarDay: Bool] {
            PeriodPicker.toggled(day, in: changes, store: world.store)
        }
        let filled = tap(today - 10)
        XCTAssertEqual(filled, Dictionary(uniqueKeysWithValues: (0 ..< 5).map { (today - 10 + $0, true) }))
        XCTAssertEqual(tap(today - 6, filled)[today - 6], false)
        XCTAssertEqual(tap(today - 5, filled).count, 6)
        XCTAssertEqual(tap(today - 2).count, 3, "Days to come can't be period days")
        XCTAssertEqual(tap(today - 38), [today - 38: false])
        XCTAssertEqual(tap(today - 39), [today - 39: true], "Next to a period only the one day changes")
    }

    func testAFilledPeriodSkipsDaysWithAnAnswer() {
        world.log(daysAgo: 8) { $0.answeredFlow = FlowLevel.none }
        let filled = PeriodPicker.toggled(today - 10, in: [:], store: world.store)
        XCTAssertEqual(Set(filled.keys), [today - 10, today - 9, today - 7, today - 6])
    }

    func testSymptomsLoggedOftenComeFirst() {
        XCTAssertTrue(SymptomPicker.usual(in: world.store).isEmpty)
        for day in 1 ... 4 {
            world.log(daysAgo: day) { $0.symptoms = day < 4 ? ["cramps", "acne"] : ["cramps", "bloating"] }
        }
        XCTAssertEqual(SymptomPicker.usual(in: world.store).map(\.id), ["cramps", "acne"])
    }

    func testWeekdayNamesStartOnTheLocalFirstDay() {
        let monday = MonthGrid.weekdayNames(firstWeekday: 2, locale: Locale(identifier: "en"))
        XCTAssertEqual(monday.first?.short, "Mon")
        XCTAssertEqual(monday.last?.full, "Sunday")
        XCTAssertEqual(MonthGrid.weekdayNames(firstWeekday: 1, locale: Locale(identifier: "ja")).first?.short, "日")
    }

    func testEverythingOnADayIsNamed() {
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
            entry.pregnancyTest = .negative
            entry.intimacy = .protected
            entry.birthControlDone = true
            entry.sleepHours = 7.5
            entry.notes = "Hi"
        }
        let items = LoggedItem.items(for: world.store.entry(on: today), in: world.store)
        XCTAssertEqual(items.map(\.text), [
            "Flow: Light", "Neutral", "Energy: Normal", "Pain: 5 of 10, moderate", "Acne", "Cramps",
            "Birth control: Yes", "Cervical fluid: Like egg white", "Ovulation test: Positive", "98.60 °F",
            "Pregnancy test: Negative", "Sex: With protection", "Sleep: 7.5 hours",
        ])
        XCTAssertEqual(Set(items.map(\.id)).count, items.count)
        XCTAssertEqual(items[4].icon, "symptom.acne")
        XCTAssertTrue(DaySummary.line(for: world.store.entry(on: today), in: world.store).hasSuffix("7.5 hours · Hi"))
        XCTAssertTrue(LoggedItem.items(for: DayEntry(day: today), in: world.store).isEmpty)
        XCTAssertEqual(
            LoggedItem.items(for: DayEntry(day: today, flow: .spotting, pain: 0), in: world.store).map(\.text),
            ["Spotting", "Pain: No pain"]
        )
        XCTAssertEqual(LogSection.allCases.filter { !$0.hasValue(in: world.store.entry(on: today)) }, [])
        XCTAssertEqual(LogSection.allCases.filter { $0.hasValue(in: DayEntry(day: today)) }, [.flow])
    }

    func testMonthsInTheYearViewAreRead() {
        world.logPeriods(startingDaysAgo: [10])
        XCTAssertEqual(
            SmallMonth(month: CalendarMonth(year: 2026, month: 6), store: world.store).spokenText,
            "June 2026, 5 period days"
        )
        XCTAssertEqual(
            SmallMonth(month: CalendarMonth(year: 2026, month: 7), store: world.store).spokenText,
            "July 2026, No period days, Likely period: Jul 3"
        )
    }

    // MARK: Log

    func testPainWords() {
        XCTAssertEqual(
            [nil, 0, 1, 3, 4, 6, 7, 10].map { PainScale.description(of: $0) },
            ["Not logged", "No pain", "1 of 10, mild", "3 of 10, mild", "4 of 10, moderate", "6 of 10, moderate",
             "7 of 10, severe", "10 of 10, severe"]
        )
    }

    func testThePainScale() {
        XCTAssertEqual(
            [0, 9, 11, 55, 109, 200, -5].map { PainScale.level(at: $0, width: 110) },
            [0, 0, 1, 5, 10, 10, 0]
        )
        XCTAssertEqual(PainScale.level(at: 5, width: 0), 10)
        XCTAssertEqual(PainScale.stepped(from: nil, direction: .increment), 0)
        XCTAssertEqual(PainScale.stepped(from: 0, direction: .decrement), 0)
        XCTAssertEqual(PainScale.stepped(from: 4, direction: .increment), 5)
        XCTAssertEqual(PainScale.stepped(from: 10, direction: .increment), 10)
    }

    func testSleepSteps() {
        XCTAssertEqual(SleepStepper.changed(nil, by: 0.5), 7)
        XCTAssertEqual(SleepStepper.changed(7, by: 0.5), 7.5)
        XCTAssertEqual(SleepStepper.changed(16, by: 0.5), 16)
        XCTAssertNil(SleepStepper.changed(0.5, by: -0.5))
    }

    func testARemovedSymptomStaysOnTheDaysThatHaveIt() throws {
        let old = try XCTUnwrap(world.store.addSymptom(named: "Old", category: .other)).id
        world.store.removeSymptom(id: old)
        func offered(_ category: SymptomCategory, _ selection: Set<String>) -> Bool {
            SymptomPicker.symptoms(in: category, from: world.store, selection: selection).contains { $0.id == old }
        }
        XCTAssertFalse(offered(.other, []))
        XCTAssertTrue(offered(.other, [old]))
        XCTAssertFalse(offered(.physical, [old]))
    }
}
