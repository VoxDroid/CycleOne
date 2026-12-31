//
//  OvulationTests.swift
//  CycleOneTests
//

@testable import CycleOne
import XCTest

/// Where ovulation is placed, and what a day is called because of it.
@MainActor
final class OvulationTests: XCTestCase {
    private let low = [36.40, 36.45, 36.38, 36.42, 36.44, 36.41]

    private func day(_ number: Int) -> CalendarDay {
        CalendarDay(number: number)
    }

    private func temperatures(_ values: [Double], from start: Int) -> [DayObservation] {
        values.enumerated().map { DayObservation(day: day(start + $0), temperature: $1) }
    }

    private func tests(_ days: Int...) -> [DayObservation] {
        days.map { DayObservation(day: day($0), hasPositiveOvulationTest: true) }
    }

    private func shift(_ observations: [DayObservation], cycleStart: Int = 0) -> CycleEngine.TemperatureShift? {
        CycleEngine.temperatureShift(in: observations, cycleStart: day(cycleStart))
    }

    /// The estimate for a cycle that starts on day 28, with a period due on day 56.
    private func next(_ signs: [DayObservation], today: Int = 47) throws -> PredictedCycle {
        let observations = bleeding([0, 28]) + signs
        let cycles = CycleEngine.cycles(from: observations)
        return try XCTUnwrap(CycleEngine.forecast(
            cycles: cycles,
            observations: observations,
            today: day(today),
            statistics: CycleEngine.statistics(for: cycles)
        ).next)
    }

    // MARK: Temperature

    func testThreeOverSix() {
        let rise = shift(temperatures(low + [36.62, 36.66, 36.70], from: 8))
        XCTAssertEqual(rise?.firstHighDay, day(14))
        XCTAssertEqual(rise?.coverline, 36.45)
        XCTAssertNotNil(shift(temperatures(low + [36.62, 36.66, 36.65], from: 8)))
        XCTAssertNil(shift(temperatures(low + [36.62, 36.66, 36.60], from: 8)))
        XCTAssertNil(shift(temperatures(low + [36.62, 36.40, 36.70], from: 8)))
        XCTAssertNil(shift(temperatures(low + [36.7, 36.7], from: 8)))
    }

    func testReadingsFarApartAreNotASustainedRise() {
        let high = [6, 9, 14].map { DayObservation(day: day($0 + 8), temperature: 36.8) }
        XCTAssertNil(shift(temperatures(low, from: 8) + high))
        let scattered = [0, 3, 6, 9, 12, 15].map { DayObservation(day: day($0), temperature: 36.4) }
        XCTAssertNil(shift(scattered + temperatures([36.8, 36.8, 36.8], from: 16)))
        XCTAssertNil(shift(temperatures(low, from: 8) + temperatures([36.8, 36.8, 36.8], from: 17)))
    }

    /// A cold used to look like ovulation, and moved the next period with it.
    func testAFeverIsNotOvulation() {
        XCTAssertNil(shift(temperatures(low + [37.9, 38.4, 37.6], from: 8)))
        let fellBack = temperatures(low + [36.8, 36.9, 36.8, 36.4, 36.41, 36.42], from: 8)
        XCTAssertNil(shift(fellBack))
        // One low reading among high ones happens.
        XCTAssertNotNil(shift(temperatures(low + [36.8, 36.9, 36.8, 36.4, 36.8, 36.9], from: 8)))
    }

    func testARiseInTheFirstWeekIsSomethingElse() {
        let early = temperatures(low + [36.7, 36.7, 36.7], from: 8)
        XCTAssertNotNil(shift(early, cycleStart: 6))
        XCTAssertNil(shift(early, cycleStart: 7))
    }

    // MARK: Tests

    func testATestMovesTheEstimate() throws {
        let estimate = try next(tests(44))
        XCTAssertEqual(estimate.ovulation.basis, .ovulationTest)
        XCTAssertEqual(estimate.ovulation.day, day(45))
        XCTAssertEqual(estimate.ovulation.window, day(40) ... day(46))
        XCTAssertEqual(estimate.periodStart, day(59))
    }

    func testTheLastRunOfPositiveTestsCounts() throws {
        XCTAssertEqual(try next(tests(38, 43, 44)).ovulation.day, day(44))
    }

    func testTestsAtTheWrongTimeAreIgnored() throws {
        XCTAssertEqual(try next(tests(33)).ovulation.basis, .calendar)
        // Late in a cycle that runs long it can still be the real thing. Long after that it's something else.
        XCTAssertEqual(try next(tests(57), today: 58).ovulation.basis, .ovulationTest)
        XCTAssertEqual(try next(tests(61), today: 62).ovulation.basis, .calendar)
    }

    func testTemperatureOutranksATestUnlessTheTestComesLater() throws {
        let warm = temperatures([36.4, 36.4, 36.4, 36.4, 36.4, 36.4, 36.7, 36.7, 36.7], from: 38)
        let both = try next(warm + tests(41))
        XCTAssertEqual(both.ovulation.basis, .temperature)
        XCTAssertEqual(both.ovulation.day, day(43))
        XCTAssertEqual(both.periodStart, day(57))

        let later = try next(warm + tests(48), today: 49)
        XCTAssertEqual(later.ovulation.basis, .ovulationTest)
        XCTAssertEqual(later.ovulation.day, day(49))
    }

    // MARK: Cycles that ended

    func testAFinishedCycleUsesItsOwnSigns() {
        func past(_ signs: [DayObservation], length: Int = 28) -> OvulationEstimate {
            let observations = bleeding([0, length]) + signs
            return CycleEngine.pastOvulation(
                in: CycleEngine.cycles(from: observations)[0],
                nextStart: day(length),
                observations: observations,
                lutealLength: 14
            )
        }
        XCTAssertEqual(past([]).day, day(14))
        XCTAssertEqual(past([]).window, day(8) ... day(16))
        XCTAssertEqual(past(tests(10)).day, day(11))
        // Five days before a period is too close to be the surge of that cycle.
        XCTAssertEqual(past(tests(22)).day, day(14))
        // A short cycle keeps ovulation out of the period and the window inside the cycle.
        XCTAssertEqual(past([], length: 19).day, day(7))
        XCTAssertEqual(past([], length: 19).window, day(1) ... day(9))
    }

    // MARK: Reading a day

    func testPhases() {
        let ovulation = OvulationEstimate(day: day(14), basis: .calendar, margin: 2, earliest: day(0))
        func phase(_ number: Int, _ estimate: OvulationEstimate? = nil) -> CyclePhase? {
            CycleEngine.phase(on: day(number), periodEnd: day(4), ovulation: estimate ?? ovulation, lastDay: day(30))
        }
        XCTAssertEqual([0, 4, 5, 12, 13, 15, 16, 30].map { phase($0) }, [
            .period, .period, .follicular, .follicular, .ovulation, .ovulation, .luteal, .luteal,
        ])
        XCTAssertNil(phase(31))
        XCTAssertNil(CycleEngine.phase(on: day(8), periodEnd: day(4), ovulation: nil, lastDay: day(30)))
    }

    func testARunningPeriodIsExpectedToLastAsLongAsUsual() {
        func end(_ observations: [DayObservation], today: Int) -> CalendarDay {
            CycleEngine.expectedPeriodEnd(
                of: CycleEngine.cycles(from: observations)[0], today: day(today), usualLength: 5
            )
        }
        let start = bleeding([0], length: 1)
        XCTAssertEqual(end(start, today: 0), day(4))
        XCTAssertEqual(end(start, today: 5), day(0))
        XCTAssertEqual(end(start + [DayObservation(day: day(1), saidNoFlow: true)], today: 1), day(0))
        XCTAssertEqual(end(bleeding([0], length: 7), today: 4), day(6))
        XCTAssertEqual(end(start + bleeding([28]), today: 0), day(0))
    }

    func testMoments() {
        let cycle = CycleEngine.cycles(from: bleeding([0]))[0]
        var forecast = CycleForecast()
        func moment(_ number: Int) -> CycleMoment {
            CycleEngine.moment(on: day(number), cycle: cycle, periodEnd: day(4), forecast: forecast)
        }
        XCTAssertEqual(moment(10), .unknown)
        forecast.expectedStart = day(28)
        forecast.expectedUntil = day(32)
        XCTAssertEqual([0, 4, 5, 27, 28, 29, 32, 33].map(moment), [
            .period(day: 1), .period(day: 5), .before(days: 23), .before(days: 1), .dueToday, .anyDay, .anyDay,
            .late(days: 5),
        ])
    }
}
