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

    private func forecast(_ observations: [DayObservation], today: Int, count: Int = 6) -> CycleForecast {
        CycleEngine.forecast(
            cycles: CycleEngine.cycles(from: observations),
            observations: observations,
            today: day(today),
            count: count
        )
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

    func testOneLightDayAtDayEighteenIsNotAPeriod() {
        let light = bleeding([118], length: 1, heavy: false)
        XCTAssertEqual(CycleEngine.cycles(from: bleeding([100]) + light).count, 1)
        XCTAssertEqual(CycleEngine.cycles(from: bleeding([100]) + bleeding([118], length: 1)).count, 2)
        XCTAssertEqual(CycleEngine.cycles(from: bleeding([100]) + bleeding([118], length: 2, heavy: false)).count, 2)
        XCTAssertEqual(CycleEngine.cycles(from: bleeding([100]) + bleeding([121], length: 1, heavy: false)).count, 2)
    }

    /// Version 1.0 waited 20 days, so a period on day 19 was dated from its second day.
    func testAShortCycleStartsOnItsRealFirstDay() {
        let cycles = CycleEngine.cycles(from: bleeding([100, 119]))
        XCTAssertEqual(cycles.last?.start, day(119))
        XCTAssertEqual(cycles.first?.length, 19)
    }

    func testExcludedCyclesAreMarked() {
        let cycles = CycleEngine.cycles(from: bleeding([100, 128]), excluding: [day(100)])
        XCTAssertEqual(cycles.map(\.isExcluded), [true, false])
    }

    // MARK: Averages

    func testStartingValuesUntilACycleIsComplete() {
        let defaults = CycleDefaults(cycleLength: 31, periodLength: 6, lutealLength: 13)
        let result = CycleEngine.statistics(for: CycleEngine.cycles(from: bleeding([100])), defaults: defaults)
        XCTAssertEqual(result.cycleLength, 31)
        XCTAssertEqual(result.periodLength, 6)
        XCTAssertEqual(result.spread, 4)
        XCTAssertNil(result.shortest)
        XCTAssertNil(result.variation)
        XCTAssertFalse(result.isIrregular)
    }

    func testAveragesUseTheLastSixCycles() {
        let starts = [0, 40, 68, 96, 124, 152, 180, 209]
        let result = CycleEngine.statistics(for: CycleEngine.cycles(from: bleeding(starts)))
        XCTAssertEqual(result.usedLengths, [28, 28, 28, 28, 28, 29])
        XCTAssertEqual(result.cycleLength, 28)
        XCTAssertEqual(result.spread, 1)
        XCTAssertEqual(result.variation, 1)
    }

    func testAForgottenPeriodDoesNotStretchTheAverage() {
        let result = CycleEngine.statistics(for: CycleEngine.cycles(from: bleeding([0, 28, 56, 112, 140])))
        XCTAssertEqual(result.usedLengths, [28, 28, 28])
        XCTAssertEqual(result.skippedLengths, [56])
        XCTAssertEqual(result.cycleLength, 28)
    }

    func testLongCyclesAreRespectedWhenTheyAreUsual() {
        let result = CycleEngine.statistics(for: CycleEngine.cycles(from: bleeding([0, 50, 101, 150])))
        XCTAssertEqual(result.cycleLength, 50)
        XCTAssertTrue(result.skippedLengths.isEmpty)
    }

    func testExcludedCyclesDoNotCount() {
        let cycles = CycleEngine.cycles(from: bleeding([0, 40, 68, 96]), excluding: [day(0)])
        XCTAssertEqual(CycleEngine.statistics(for: cycles).usedLengths, [28, 28])
    }

    func testIrregularNeedsThreeCyclesMoreThanNineDaysApart() {
        func lengths(_ starts: [Int]) -> CycleStatistics {
            CycleEngine.statistics(for: CycleEngine.cycles(from: bleeding(starts)))
        }
        XCTAssertTrue(lengths([0, 25, 60, 88]).isIrregular)
        XCTAssertFalse(lengths([0, 25, 59, 87]).isIrregular)
        XCTAssertFalse(lengths([0, 25, 60]).isIrregular)
        XCTAssertEqual(lengths([0, 25, 60]).spread, 8)
    }

    func testMedian() {
        XCTAssertEqual(CycleEngine.median(of: []), 0)
        XCTAssertEqual(CycleEngine.median(of: [5, 1, 3]), 3)
        XCTAssertEqual(CycleEngine.median(of: [4, 1, 3, 2]), 2.5)
    }

    // MARK: Forecast

    func testNextPeriodFollowsTheAverage() throws {
        let next = try XCTUnwrap(forecast(bleeding([0, 28, 57]), today: 60).next)
        XCTAssertEqual(next.periodStart, day(57 + 29))
        XCTAssertEqual(next.period, day(86) ... day(90))
        XCTAssertEqual(next.startRange, day(84) ... day(88))
        XCTAssertEqual(next.ovulation, day(72))
        XCTAssertEqual(next.fertileWindow, day(67) ... day(73))
        XCTAssertEqual(next.basis, .calendar)
    }

    func testLaterPeriodsAreLessCertain() {
        let result = forecast(bleeding([0, 28, 56]), today: 60)
        XCTAssertEqual(result.upcoming.map(\.periodStart), [84, 112, 140, 168, 196, 224].map(day))
        XCTAssertEqual(result.upcoming.map(\.spread), [2, 3, 3, 4, 4, 5])
        XCTAssertEqual(result.daysLate, 0)
        XCTAssertEqual(forecast(bleeding([0]), today: 1, count: 1).upcoming.count, 1)
    }

    func testALatePeriodPushesTheNextOnesBack() {
        let result = forecast(bleeding([0, 28, 56]), today: 90)
        XCTAssertEqual(result.daysLate, 6)
        XCTAssertEqual(result.upcoming[0].periodStart, day(84))
        XCTAssertEqual(result.upcoming[1].periodStart, day(118))
    }

    func testNothingIsForecastFromAnOldPeriod() {
        XCTAssertNotNil(forecast(bleeding([0]), today: 89).next)
        XCTAssertNil(forecast(bleeding([0]), today: 90).next)
        XCTAssertNil(forecast([], today: 0).next)
    }

    // MARK: Ovulation

    private func temperatures(_ values: [Double], from start: Int) -> [DayObservation] {
        values.enumerated().map { DayObservation(day: day(start + $0), temperature: $1) }
    }

    func testThreeOverSix() {
        let low = [36.40, 36.45, 36.38, 36.42, 36.44, 36.41]
        let rise = CycleEngine.temperatureShift(in: temperatures(low + [36.62, 36.66, 36.70], from: 8))
        XCTAssertEqual(rise?.firstHighDay, day(14))
        XCTAssertEqual(rise?.coverline, 36.45)
        XCTAssertNil(CycleEngine.temperatureShift(in: temperatures(low + [36.62, 36.66, 36.60], from: 8)))
        XCTAssertNil(CycleEngine.temperatureShift(in: temperatures(low + [36.62, 36.40, 36.70], from: 8)))
        XCTAssertNil(CycleEngine.temperatureShift(in: temperatures(low + [36.7, 36.7], from: 8)))
    }

    func testReadingsFarApartAreNotASustainedRise() {
        let low = temperatures([36.4, 36.4, 36.4, 36.4, 36.4, 36.4], from: 0)
        let high = [6, 9, 14].map { DayObservation(day: day($0), temperature: 36.8) }
        XCTAssertNil(CycleEngine.temperatureShift(in: low + high))
    }

    func testTemperatureOutranksATestWhichOutranksTheCalendar() throws {
        let period = bleeding([0, 28])
        var test = DayObservation(day: day(45))
        test.hasPositiveOvulationTest = true
        let byTest = try XCTUnwrap(forecast(period + [test], today: 47).next)
        XCTAssertEqual(byTest.basis, .ovulationTest)
        XCTAssertEqual(byTest.ovulation, day(46))
        XCTAssertEqual(byTest.periodStart, day(60))

        let warm = temperatures([36.4, 36.4, 36.4, 36.4, 36.4, 36.4, 36.7, 36.7, 36.7], from: 38)
        let byWarmth = try XCTUnwrap(forecast(period + warm + [test], today: 47).next)
        XCTAssertEqual(byWarmth.basis, .temperature)
        XCTAssertEqual(byWarmth.ovulation, day(43))
        XCTAssertEqual(byWarmth.periodStart, day(57))
    }

    // MARK: Phases

    func testPhasesOfACycle() {
        let observations = bleeding([0, 28], length: 5)
        let cycles = CycleEngine.cycles(from: observations)
        let statistics = CycleEngine.statistics(for: cycles)
        let coming = forecast(observations, today: 30)

        func phase(_ number: Int, forecast: CycleForecast) -> CyclePhase? {
            CycleEngine.phase(
                on: day(number),
                cycles: cycles,
                forecast: forecast,
                statistics: statistics,
                lutealLength: 14
            )
        }

        XCTAssertNil(phase(-1, forecast: coming))
        XCTAssertEqual([0, 4, 5, 12, 13, 15, 16, 27].map { phase($0, forecast: coming) }, [
            .period, .period, .follicular, .follicular, .ovulation, .ovulation, .luteal, .luteal,
        ])
        XCTAssertEqual(phase(32, forecast: coming), .period)
        XCTAssertEqual(phase(41, forecast: coming), .ovulation)
        XCTAssertEqual(phase(60, forecast: coming), .luteal)
        XCTAssertNil(phase(30, forecast: CycleForecast()))
    }

    func testARunningPeriodIsExpectedToLastAsLongAsUsual() {
        let observations = bleeding([0], length: 5) + bleeding([28], length: 1)
        let cycles = CycleEngine.cycles(from: observations)
        let phase = CycleEngine.phase(
            on: day(31),
            cycles: cycles,
            forecast: forecast(observations, today: 28),
            statistics: CycleEngine.statistics(for: cycles),
            lutealLength: 14
        )
        XCTAssertEqual(phase, .period)
    }
}
