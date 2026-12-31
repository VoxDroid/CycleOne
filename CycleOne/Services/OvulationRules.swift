//
//  OvulationRules.swift
//  CycleOne
//

import Foundation

/// Where ovulation is placed in a cycle, from the calendar or from what the body showed.
nonisolated extension CycleEngine {
    /// Readings at or above this are a fever, not a basal temperature.
    static let feverCelsius = 37.5

    /// The estimate for a cycle that has ended.
    static func pastOvulation(
        in cycle: CycleSpan,
        nextStart: CalendarDay,
        observations: [DayObservation],
        lutealLength: Int
    ) -> OvulationEstimate {
        if let evidence = ovulationEvidence(in: cycle, observations: observations, until: nextStart - 1),
           (7 ... 19).contains(nextStart - evidence.day)
        {
            return evidence
        }
        return calendarOvulation(before: nextStart, cycleStart: cycle.start, lutealLength: lutealLength, spread: 2)
    }

    static func calendarOvulation(
        before nextStart: CalendarDay,
        cycleStart: CalendarDay,
        lutealLength: Int,
        spread: Int
    ) -> OvulationEstimate {
        OvulationEstimate(
            day: max(nextStart - lutealLength, cycleStart + (earliestOvulationDay - 1)),
            basis: .calendar,
            margin: min(spread / 2, 3),
            earliest: cycleStart
        )
    }

    /// - Parameter until: The day the period was due. A test that turns positive after it can mean other things.
    static func ovulationEvidence(
        in cycle: CycleSpan,
        observations: [DayObservation],
        until: CalendarDay
    ) -> OvulationEstimate? {
        let inCycle = observations.filter { cycle.contains($0.day) }.sorted { $0.day < $1.day }
        let shift = temperatureShift(in: inCycle, cycleStart: cycle.start)
        let positive = firstPositiveTest(in: inCycle, from: cycle.start + 6, until: until)

        func estimate(_ day: CalendarDay, _ basis: OvulationBasis) -> OvulationEstimate {
            OvulationEstimate(day: day, basis: basis, margin: 0, earliest: cycle.start)
        }

        // A test that turns positive well after a rise shows that the rise was something else.
        if let shift, (positive ?? shift.firstHighDay) <= shift.firstHighDay + 2 {
            return estimate(shift.firstHighDay - 1, .temperature)
        }
        return positive.map { estimate($0 + 1, .ovulationTest) }
    }

    /// The first day of the last run of positive tests. The hormone surge starts there.
    private static func firstPositiveTest(
        in observations: [DayObservation],
        from first: CalendarDay,
        until last: CalendarDay
    ) -> CalendarDay? {
        let days = observations.filter { $0.hasPositiveOvulationTest && $0.day >= first && $0.day <= last }.map(\.day)
        return days.indices.last { $0 == 0 || days[$0] - days[$0 - 1] > 2 }.map { days[$0] }
    }

    struct TemperatureShift: Equatable, Sendable {
        let firstHighDay: CalendarDay
        /// The highest of the six readings before the rise.
        let coverline: Double
    }

    /// The "three over six" rule: three readings in a row above the six before them,
    /// with the third at least 0.2 °C higher. A rise that falls back within a few days doesn't count.
    static func temperatureShift(in observations: [DayObservation], cycleStart: CalendarDay) -> TemperatureShift? {
        let readings = observations.compactMap { observation in
            observation.temperature.flatMap { $0 < feverCelsius ? (day: observation.day, value: $0) : nil }
        }
        guard readings.count >= 9 else { return nil }

        for index in 6 ... readings.count - 3 where readings[index].day >= cycleStart + earliestOvulationDay {
            let firstHigh = readings[index].day
            let coverline = readings[index - 6 ..< index].map(\.value).max() ?? 0
            // Readings with holes between them don't show when the change happened.
            let isTight = readings[index - 1].day - readings[index - 6].day <= 10
                && firstHigh - readings[index - 1].day <= 3
                && readings[index + 2].day - firstHigh <= 4
            let isRaised = readings[index ..< index + 3].allSatisfy { $0.value > coverline }
                && readings[index + 2].value - coverline >= 0.2 - 0.0001
            let lowAgain = readings[(index + 3)...].filter { $0.day - firstHigh <= 8 && $0.value <= coverline }
            if isTight, isRaised, lowAgain.count < 2 {
                return TemperatureShift(firstHighDay: firstHigh, coverline: coverline)
            }
        }
        return nil
    }
}
