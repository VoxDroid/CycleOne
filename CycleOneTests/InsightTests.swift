//
//  InsightTests.swift
//  CycleOneTests
//

@testable import CycleOne
import XCTest

@MainActor
final class PatternFinderTests: XCTestCase {
    private var world = TestWorld()
    private let today = TestWorld.today

    override func setUp() async throws {
        world = TestWorld()
    }

    private func patterns() -> [SymptomPattern] {
        PatternFinder.patterns(entries: world.store.entries, cycles: world.store.cycles, length: 28)
    }

    func testDaysAreCountedFromTheStartOfEachCycle() throws {
        world.logPeriods(startingDaysAgo: [58, 30, 2])
        for daysAgo in [57, 29, 28] {
            world.log(daysAgo: daysAgo) { $0.symptoms = ["cramps"] }
        }
        world.log(daysAgo: 57) { $0.symptoms.insert("acne") }
        // Before the first period there's no cycle to place it in.
        world.log(daysAgo: 70) { $0.symptoms = ["nausea"] }

        XCTAssertEqual(patterns().map(\.id), ["cramps", "acne"])
        let cramps = try XCTUnwrap(patterns().first)
        XCTAssertEqual(cramps.count, 3)
        XCTAssertEqual(cramps.cyclesWithIt, 2)
        XCTAssertEqual(cramps.usualDays, 2 ... 3)
        XCTAssertEqual(cramps.frequencyByDay.count, 28)
        XCTAssertEqual(cramps.frequencyByDay[1], 2.0 / 3, accuracy: 0.001)
        XCTAssertEqual(cramps.frequencyByDay[2], 1.0 / 3, accuracy: 0.001)
        XCTAssertEqual(cramps.frequencyByDay[5], 0)
    }

    func testDaysPastTheUsualLengthStillCount() throws {
        world.logPeriods(startingDaysAgo: [40, 5])
        world.log(daysAgo: 8) { $0.symptoms = ["acne"] }
        let acne = try XCTUnwrap(patterns().first)
        XCTAssertEqual(acne.count, 1)
        XCTAssertNil(acne.usualDays, "Once is not a habit")
        XCTAssertEqual(acne.frequencyByDay.reduce(0, +), 0)
    }

    /// A symptom from all over the cycle used to be given "usual days" as well.
    func testNoHabitIsClaimedForSomethingThatComesAnyTime() throws {
        world.logPeriods(startingDaysAgo: [58, 30, 2])
        for daysAgo in [57, 45, 33, 29, 14, 4] {
            world.log(daysAgo: daysAgo) { $0.symptoms = ["headache"] }
        }
        XCTAssertNil(try XCTUnwrap(patterns().first).usualDays)
    }

    private func expected(daysAgo: Int = 0) -> [ExpectedSymptom] {
        PatternFinder.expected(
            on: today - daysAgo,
            entries: world.store.entries,
            cycles: world.store.cycles,
            nextStart: world.store.forecast.next?.periodStart
        )
    }

    /// Cycles of 28, 31 and 28 days with bloating three days before each period.
    func testLateSymptomsAreCountedBackFromTheNextPeriod() {
        world.logPeriods(startingDaysAgo: [112, 84, 53, 25])
        for start in [84, 53, 25] {
            world.log(daysAgo: start + 3) { $0.symptoms = ["bloating"] }
        }
        XCTAssertEqual(world.store.forecast.next?.periodStart, today + 4)
        XCTAssertEqual(expected(), [ExpectedSymptom(id: "bloating", hits: 3, cycles: 3)])
        XCTAssertTrue(expected(daysAgo: 10).isEmpty)
    }

    func testThreeFullCyclesAreNeededFirst() {
        world.logPeriods(startingDaysAgo: [58, 30, 2])
        for start in [58, 30] {
            world.log(daysAgo: start - 2) { $0.symptoms = ["cramps"] }
        }
        XCTAssertTrue(expected().isEmpty)
        XCTAssertTrue(expected(daysAgo: 400).isEmpty)
    }

    func testNothingIsExpectedDuringABreak() {
        world.logPeriods(startingDaysAgo: [114, 86, 58, 30])
        for start in [114, 86, 58] {
            world.log(daysAgo: start - 18) { $0.symptoms = ["bloating"] }
        }
        XCTAssertEqual(expected(daysAgo: 12).map(\.id), ["bloating"])
        world.store.setSituation(.pregnant, from: today - 30)
        XCTAssertTrue(expected(daysAgo: 12).isEmpty)
    }

    func testASymptomHasToComeBackInHalfOfThem() {
        world.logPeriods(startingDaysAgo: [115, 87, 58, 30, 2])
        for start in [87, 58] {
            world.log(daysAgo: start - 2) { $0.symptoms = ["cramps"] }
        }
        world.log(daysAgo: 28) { $0.symptoms = ["acne"] }
        XCTAssertEqual(expected(), [ExpectedSymptom(id: "cramps", hits: 2, cycles: 4)])
    }

    func testAveragePain() {
        world.logPeriods(startingDaysAgo: [30, 2])
        world.log(daysAgo: 30) { $0.pain = 8 }
        world.log(daysAgo: 2) { $0.pain = 5 }
        world.log(daysAgo: 90) { $0.pain = 9 }
        let points = PatternFinder.painByDay(entries: world.store.entries, cycles: world.store.cycles, length: 28)
        // Days nobody rated aren't days without pain.
        XCTAssertEqual(points.map(\.day), [1])
        XCTAssertEqual(points[0].pain, 6.5)
    }

    func testMoodsByPhase() {
        let phases: [CalendarDay: CyclePhase] = [
            today - 1: .luteal, today - 2: .period, today - 3: .period, today - 4: .period, today - 5: .period,
        ]
        for (daysAgo, mood) in [1: Mood.angry, 2: .happy, 3: .sad, 4: .happy, 6: .calm] {
            world.log(daysAgo: daysAgo) { $0.mood = mood }
        }
        world.log(daysAgo: 5) { $0.pain = 1 }
        let result = PatternFinder.moods(entries: world.store.entries) { phases[$0] }
        XCTAssertEqual(result.map(\.phase), [.period, .luteal])
        XCTAssertEqual(result[0].shares, [MoodShare(mood: .happy, count: 2), MoodShare(mood: .sad, count: 1)])
        XCTAssertEqual(result[1].shares.map(\.id), [.angry])
    }

    func testTheFindingOnTop() {
        func finding() -> String? {
            Finding.lead(patterns: patterns(), statistics: world.store.statistics, store: world.store)?.text
        }
        world.logPeriods(startingDaysAgo: [58, 30, 2])
        XCTAssertNil(finding())
        world.logPeriods(startingDaysAgo: [86])
        XCTAssertEqual(finding(), "Your recent cycles all took 28 days.")
        world.logPeriods(startingDaysAgo: [116])
        XCTAssertEqual(finding(), "Your recent cycles took between 28 and 30 days.")
        for start in [86, 58, 30] {
            world.log(daysAgo: start - 1) { $0.symptoms = ["cramps"] }
        }
        XCTAssertEqual(finding(), "Cramps: Day 2, in 3 of your cycles")
    }
}

@MainActor
final class HealthNoteTests: XCTestCase {
    override func setUp() async throws {
        L10nTesting.use(.english)
    }

    private func notes(
        lengths: [Int],
        periodLength: Int = 5,
        daysSinceLast: Int = 10,
        entries: [CalendarDay: DayEntry] = [:],
        extraBleeding: [Int] = [],
        situation: LifeSituation = .tracking
    ) -> [HealthNote] {
        var starts = [1000]
        for length in lengths {
            starts.append(starts[starts.count - 1] + length)
        }
        var observations = bleeding(starts, length: periodLength)
        observations += extraBleeding.map { DayObservation(day: CalendarDay(number: $0), isBleeding: true) }
        let cycles = CycleEngine.cycles(from: observations)
        return HealthNote.notes(
            for: cycles,
            statistics: CycleEngine.statistics(for: cycles),
            entries: entries,
            today: CalendarDay(number: starts[starts.count - 1] + daysSinceLast),
            situation: situation
        )
    }

    func testAnOrdinaryLogHasNoNotes() {
        XCTAssertEqual(notes(lengths: [28, 30, 27, 33]), [])
        XCTAssertEqual(notes(lengths: []), [])
        // Exactly on the limits is still ordinary.
        XCTAssertEqual(notes(lengths: [35, 35, 35], periodLength: 7), [])
        XCTAssertEqual(notes(lengths: [21, 21, 30]), [])
    }

    func testShortAndLongCyclesNeedToHappenTwice() {
        XCTAssertEqual(notes(lengths: [20, 28]), [])
        XCTAssertEqual(notes(lengths: [20, 19]), [.shortCycles(count: 2)])
        XCTAssertEqual(notes(lengths: [36, 28]), [])
        XCTAssertEqual(notes(lengths: [36, 40]), [.longCycles(count: 2)])
    }

    func testCyclesThatVaryALot() {
        XCTAssertEqual(notes(lengths: [24, 28, 34]), [.variableCycles(difference: 10)])
    }

    func testLongPeriods() {
        XCTAssertEqual(notes(lengths: [28, 28], periodLength: 8), [.longPeriods(count: 2)])
    }

    func testThreeMonthsWithoutAPeriod() {
        XCTAssertEqual(notes(lengths: [], daysSinceLast: 89), [])
        XCTAssertEqual(notes(lengths: [], daysSinceLast: 90), [.noPeriod(days: 90)])
    }

    /// One forgotten period used to set off a note about long and uneven cycles.
    func testAForgottenPeriodIsNotAWarning() {
        XCTAssertEqual(notes(lengths: [28, 28, 56, 28]), [])
    }

    func testSomeSituationsExplainTheNumbers() {
        XCTAssertEqual(notes(lengths: [24, 28, 40, 40], situation: .perimenopause), [])
        XCTAssertEqual(notes(lengths: [], daysSinceLast: 200, situation: .postpartum), [])
        XCTAssertEqual(
            notes(lengths: [28, 28], periodLength: 9, situation: .perimenopause),
            [.longPeriods(count: 2)]
        )
    }

    func testBleedingBetweenPeriods() {
        XCTAssertEqual(notes(lengths: [28, 28], extraBleeding: [1012]), [])
        XCTAssertEqual(notes(lengths: [28, 28], extraBleeding: [1012, 1040]), [.bleedingBetweenPeriods(count: 2)])
    }

    func testSeverePainInTheLastThreeMonths() {
        let today = CalendarDay(number: 1010)
        func pain(_ offsets: [Int]) -> [CalendarDay: DayEntry] {
            Dictionary(uniqueKeysWithValues: offsets.map { (today - $0, DayEntry(day: today - $0, pain: 8)) })
        }
        XCTAssertEqual(notes(lengths: [], entries: pain([1, 91])), [])
        XCTAssertEqual(notes(lengths: [], entries: pain([1, 90])), [.severePain(days: 2)])
    }

    func testEveryNoteNamesItsSource() {
        let all: [HealthNote] = [
            .shortCycles(count: 2), .longCycles(count: 3), .variableCycles(difference: 12), .longPeriods(count: 2),
            .noPeriod(days: 95), .bleedingBetweenPeriods(count: 2), .severePain(days: 4),
        ]
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
        XCTAssertEqual(all[0].text, "2 of your recent cycles were shorter than 21 days.")
        XCTAssertEqual(all[4].text.prefix(41), "No period has been logged for 95 days. If")
        for note in all {
            XCTAssertFalse(note.text.hasPrefix("note."))
            XCTAssertEqual(note.link.scheme, "https")
            XCTAssertFalse(note.source.isEmpty)
        }
        XCTAssertEqual(all[2].link, HealthNote.figo)
        XCTAssertEqual(all[6].link, HealthNote.periodPain)
        XCTAssertEqual(all[3].link, HealthNote.medlinePlus)
        XCTAssertEqual(all[0].link, HealthNote.nichd)
    }

    /// No bleeding for months is common with an implant and no reason to worry anyone.
    func testHormonesExplainAMissingPeriod() {
        let cycles = CycleEngine.cycles(from: bleeding([0, 19, 49, 68]))
        func notes(_ usesHormones: Bool) -> [String] {
            HealthNote.notes(
                for: cycles,
                statistics: CycleEngine.statistics(for: cycles),
                entries: [:],
                today: CalendarDay(number: 200),
                usesHormones: usesHormones
            ).map(\.id)
        }
        XCTAssertEqual(notes(false), ["no_period", "short_cycles", "variable_cycles"])
        XCTAssertEqual(notes(true), [])
    }
}
