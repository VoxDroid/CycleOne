//
//  CycleEngineTests.swift
//  CycleOneTests
//

@testable import CycleOne
import XCTest

@MainActor
final class CycleEngineTests: XCTestCase {
    private func day(_ number: Int) -> CalendarDay {
        CalendarDay(number: number)
    }

    private func light(_ start: Int, length: Int) -> [DayObservation] {
        bleeding([start], length: length, heavy: false)
    }

    private func forecast(_ observations: [DayObservation], today: Int, count: Int = 6) -> CycleForecast {
        let cycles = CycleEngine.cycles(from: observations)
        return CycleEngine.forecast(
            cycles: cycles,
            observations: observations,
            today: day(today),
            statistics: CycleEngine.statistics(for: cycles),
            count: count
        )
    }

    private func statistics(_ starts: [Int], minimumSpread: Int = 0) -> CycleStatistics {
        CycleEngine.statistics(for: CycleEngine.cycles(from: bleeding(starts)), minimumSpread: minimumSpread)
    }

    // MARK: Cycles

    func testNoBleedingMeansNoCycles() {
        XCTAssertTrue(CycleEngine.cycles(from: [DayObservation(day: day(1))]).isEmpty)
    }

    func testCyclesRunFromPeriodToPeriod() {
        let cycles = CycleEngine.cycles(from: bleeding([100, 129, 157]).shuffled())
        XCTAssertEqual(cycles.map(\.start), [day(100), day(129), day(157)])
        XCTAssertEqual(cycles.map(\.length), [29, 28, nil])
        XCTAssertEqual(cycles.map(\.periodLength), [5, 5, 5])
        XCTAssertEqual(cycles[0].id, day(100))
        XCTAssertEqual(cycles[0].cycleDay(of: day(100)), 1)
        XCTAssertTrue(cycles[0].contains(day(128)))
        XCTAssertFalse(cycles[0].contains(day(129)))
        XCTAssertTrue(cycles[2].contains(day(400)))
    }

    func testTwoDryDaysDoNotSplitAPeriod() {
        let cycles = CycleEngine.cycles(from: bleeding([100], length: 2) + bleeding([104], length: 1))
        XCTAssertEqual(cycles.count, 1)
        XCTAssertEqual(cycles[0].periodLength, 5)
        XCTAssertTrue(cycles[0].bleedingBetweenPeriods.isEmpty)
    }

    func testBleedingSoonAfterAPeriodStaysInTheSameCycle() {
        let cycles = CycleEngine.cycles(from: bleeding([100, 129]) + bleeding([112], length: 2))
        XCTAssertEqual(cycles.map(\.start), [day(100), day(129)])
        XCTAssertEqual(cycles[0].bleedingBetweenPeriods, [day(112), day(113)])
        XCTAssertEqual(cycles[0].periodLength, 5)
    }

    func testAThinBleedNeedsMoreTimeToCountAsAPeriod() {
        func count(_ extra: [DayObservation]) -> Int {
            CycleEngine.cycles(from: bleeding([100]) + extra).count
        }
        XCTAssertEqual(count(light(118, length: 1)), 1)
        XCTAssertEqual(count(light(118, length: 2)), 1)
        XCTAssertEqual(count(light(118, length: 3)), 2)
        XCTAssertEqual(count(bleeding([118], length: 1)), 2)
        XCTAssertEqual(count(light(120, length: 2)), 1)
        XCTAssertEqual(count(light(121, length: 2)), 2)
        XCTAssertEqual(count(bleeding([114])), 1)
        XCTAssertEqual(count(bleeding([115])), 2)
    }

    /// Two light days a week before a period used to become the period, which moved every later estimate.
    func testALightBleedShortlyBeforeAPeriodBelongsToThatPeriod() {
        let cycles = CycleEngine.cycles(from: bleeding([100, 130]) + light(123, length: 2))
        XCTAssertEqual(cycles.map(\.start), [day(100), day(130)])
        XCTAssertEqual(cycles[0].bleedingBetweenPeriods, [day(123), day(124)])
        // With nothing logged before it, there's no cycle to put it in.
        let first = CycleEngine.cycles(from: light(92, length: 1) + bleeding([100]))
        XCTAssertEqual(first.map(\.start), [day(100)])
        XCTAssertTrue(first[0].bleedingBetweenPeriods.isEmpty)
    }

    /// Several short bleeds in a row, or one marked as medium, used to take the place of the real period.
    func testAShortBleedNeverSwallowsThePeriodAfterIt() {
        let twice = light(122, length: 1) + light(126, length: 1)
        XCTAssertEqual(CycleEngine.cycles(from: bleeding([100, 130]) + twice).map(\.start), [day(100), day(130)])
        let medium = bleeding([123], length: 1, heavy: false)
        XCTAssertEqual(CycleEngine.cycles(from: bleeding([100, 130]) + medium).map(\.start), [day(100), day(130)])
        // Someone who only logs first days still gets a cycle from each.
        XCTAssertEqual(CycleEngine.cycles(from: bleeding([100, 128, 156], length: 1)).count, 3)
    }

    func testSpottingCountsOnlyAwayFromAPeriod() {
        let spots = [106, 107, 115, 125, 126].map { DayObservation(day: day($0), isSpotting: true) }
        let cycles = CycleEngine.cycles(from: bleeding([100, 129]) + spots)
        XCTAssertEqual(cycles[0].bleedingBetweenPeriods, [day(107), day(115), day(125)])
        let running = CycleEngine.cycles(from: bleeding([100]) + spots)
        XCTAssertEqual(running[0].bleedingBetweenPeriods, [day(107), day(115), day(125), day(126)])
    }

    /// Version 1.0 waited 20 days, so a period on day 19 was dated from its second day.
    func testAShortCycleStartsOnItsRealFirstDay() {
        let cycles = CycleEngine.cycles(from: bleeding([100, 119]))
        XCTAssertEqual(cycles.last?.start, day(119))
        XCTAssertEqual(cycles.first?.length, 19)
    }

    func testSayingThereIsNoFlowEndsThePeriod() {
        let period = bleeding([100], length: 3)
        func isOver(_ number: Int) -> Bool {
            CycleEngine.cycles(from: period + [DayObservation(day: day(number), saidNoFlow: true)])[0].isPeriodOver
        }
        XCTAssertFalse(isOver(101))
        XCTAssertTrue(isOver(103))
        XCTAssertTrue(isOver(105))
        XCTAssertFalse(isOver(106))
    }

    func testExcludedAndPausedCyclesDoNotCount() {
        let cycles = CycleEngine.cycles(
            from: bleeding([100, 128, 156, 184]),
            excluding: [day(100)],
            pauses: [day(150) ... day(156)]
        )
        XCTAssertEqual(cycles.map(\.isExcluded), [true, false, false, false])
        XCTAssertEqual(cycles.map(\.isPaused), [false, true, false, false])
        XCTAssertEqual(cycles.map(\.counts), [false, false, true, true])
    }

    // MARK: Averages

    func testStartingValuesUntilACycleIsComplete() {
        let defaults = CycleDefaults(cycleLength: 31, periodLength: 6, lutealLength: 13)
        let result = CycleEngine.statistics(for: CycleEngine.cycles(from: bleeding([100])), defaults: defaults)
        XCTAssertEqual(result.cycleLength, 31)
        XCTAssertEqual(result.periodLength, 6)
        XCTAssertEqual(result.spread, 4)
        XCTAssertNil(result.shortest)
        XCTAssertNil(result.longest)
        XCTAssertNil(result.variation)
        XCTAssertFalse(result.isIrregular)
    }

    func testAveragesUseTheLastSixCycles() {
        let result = statistics([0, 40, 68, 96, 124, 152, 180, 209])
        XCTAssertEqual(result.usedLengths, [28, 28, 28, 28, 28, 29])
        XCTAssertEqual(result.cycleLength, 28)
        XCTAssertEqual(result.variation, 1)
        XCTAssertEqual([result.shortest, result.longest], [28, 29])
    }

    /// A few cycles that happen to match don't prove that the next one will.
    func testFewCyclesNeverPromiseMuch() {
        XCTAssertEqual(statistics([0, 28]).spread, 4)
        XCTAssertEqual(statistics([0, 28, 56]).spread, 4)
        XCTAssertEqual(statistics([0, 28, 56, 84]).spread, 3)
        XCTAssertEqual(statistics([0, 28, 56, 84, 112, 140, 168]).spread, 2)
        XCTAssertEqual(statistics([0, 28, 56, 84], minimumSpread: 7).spread, 7)
        XCTAssertEqual(statistics([0, 20, 60, 85, 125, 145]).spread, 10)
    }

    func testOneLongPeriodDoesNotChangeTheUsualLength() {
        let observations = bleeding([0], length: 11) + bleeding([28, 56, 84], length: 4)
        XCTAssertEqual(CycleEngine.statistics(for: CycleEngine.cycles(from: observations)).periodLength, 4)
    }

    func testAForgottenPeriodDoesNotStretchTheAverage() {
        let result = statistics([0, 28, 56, 112, 140])
        XCTAssertEqual(result.usedLengths, [28, 28, 28])
        XCTAssertEqual(result.skippedLengths, [56])
        XCTAssertEqual(result.cycleLength, 28)
        XCTAssertEqual(statistics([0, 28, 84]).skippedLengths, [56])
        // Unless the person says that it really was that long.
        let cycles = CycleEngine.cycles(from: bleeding([0, 28, 84]), confirmed: [day(28)])
        XCTAssertEqual(CycleEngine.statistics(for: cycles).usedLengths, [28, 56])
    }

    func testLongCyclesAreRespectedWhenTheyAreUsual() {
        XCTAssertEqual(statistics([0, 50, 101, 150]).cycleLength, 50)
        XCTAssertTrue(statistics([0, 50, 101, 150]).skippedLengths.isEmpty)
        XCTAssertEqual(statistics([0, 28, 88, 116, 176, 204]).usedLengths, [28, 60, 28, 60, 28])
    }

    func testExcludedCyclesStayOutOfTheAverage() {
        let cycles = CycleEngine.cycles(from: bleeding([0, 40, 68, 96]), excluding: [day(0)])
        XCTAssertEqual(CycleEngine.statistics(for: cycles).usedLengths, [28, 28])
    }

    func testIrregularNeedsThreeCyclesMoreThanNineDaysApart() {
        XCTAssertTrue(statistics([0, 25, 60, 88]).isIrregular)
        XCTAssertFalse(statistics([0, 25, 59, 87]).isIrregular)
        XCTAssertFalse(statistics([0, 25, 60]).isIrregular)
        XCTAssertEqual(statistics([0, 25, 60]).spread, 8)
    }

    func testMedian() {
        XCTAssertEqual(CycleEngine.median(of: []), 0)
        XCTAssertEqual(CycleEngine.median(of: [5, 1, 3]), 3)
        XCTAssertEqual(CycleEngine.median(of: [4, 1, 3, 2]), 2.5)
    }

    // MARK: Forecast

    func testNextPeriodFollowsTheAverage() throws {
        let result = forecast(bleeding([0, 28, 57]), today: 60)
        let next = try XCTUnwrap(result.next)
        XCTAssertEqual(next.id, day(86))
        XCTAssertEqual(next.period, day(86) ... day(90))
        XCTAssertEqual(next.startRange, day(82) ... day(90))
        XCTAssertEqual(next.ovulation.day, day(72))
        XCTAssertEqual(next.ovulation.basis, .calendar)
        // Counted on the calendar, so two days wider on both sides than the six fertile days and the one after.
        XCTAssertEqual(next.ovulation.window, day(65) ... day(75))
        XCTAssertEqual(result.expectedStart, day(86))
        XCTAssertEqual(result.expectedUntil, day(90))
    }

    func testLaterPeriodsAreLessCertain() {
        let result = forecast(bleeding([0, 28, 56]), today: 60)
        XCTAssertEqual(result.upcoming.map(\.periodStart), [84, 112, 140, 168, 196, 224].map(day))
        XCTAssertEqual(result.upcoming.map(\.spread), [4, 6, 7, 8, 9, 10])
        XCTAssertEqual(result.upcoming[1].startRange, day(106) ... day(118))
        XCTAssertEqual(result.upcoming[1].ovulation.window, day(98 - 8) ... day(98 + 4))
        XCTAssertEqual(forecast(bleeding([0]), today: 1, count: 1).upcoming.count, 1)
        XCTAssertEqual(forecast(bleeding([0]), today: 1, count: 13).upcoming.last?.spread, 14)
    }

    /// Four days past the likeliest day is still an ordinary cycle, so nobody is told they're late.
    func testLateMeansPastTheLikelyRange() {
        let inside = forecast(bleeding([0, 28, 56]), today: 88)
        XCTAssertEqual(inside.daysLate, 0)
        XCTAssertEqual(inside.next?.periodStart, day(88))
        XCTAssertEqual(inside.next?.startRange, day(88) ... day(88))

        let late = forecast(bleeding([0, 28, 56]), today: 90)
        XCTAssertEqual(late.daysLate, 6)
        XCTAssertEqual(late.expectedStart, day(84))
        XCTAssertEqual(late.upcoming[0].periodStart, day(90))
        XCTAssertEqual(late.upcoming[1].periodStart, day(118))
    }

    func testNothingIsForecastFromAnOldPeriod() {
        XCTAssertNotNil(forecast(bleeding([0]), today: 89).next)
        XCTAssertNil(forecast(bleeding([0]), today: 90).next)
        XCTAssertNil(forecast([], today: 0).next)
        XCTAssertEqual(CycleEngine.staleAfterDays(cycleLength: 60), 105)
    }

    func testNothingIsForecastFromAPausedCycle() {
        let observations = bleeding([0])
        let paused = CycleEngine.cycles(from: observations, pauses: [day(10) ... day(200)])
        XCTAssertEqual(CycleEngine.forecast(
            cycles: paused, observations: observations, today: day(12), statistics: CycleStatistics()
        ), CycleForecast())
    }
}
