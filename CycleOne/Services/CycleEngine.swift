//
//  CycleEngine.swift
//  CycleOne
//

import Foundation

/// What the engine needs to know about a logged day.
nonisolated struct DayObservation: Equatable, Sendable {
    var day: CalendarDay
    /// Light, medium or heavy flow. Spotting doesn't count as bleeding here.
    var isBleeding = false
    var isHeavyBleeding = false
    /// Basal body temperature in degrees Celsius.
    var temperature: Double?
    var hasPositiveOvulationTest = false
}

/// One cycle: from the first day of a period up to the day before the next one.
nonisolated struct CycleSpan: Hashable, Identifiable, Sendable {
    let start: CalendarDay
    let periodEnd: CalendarDay
    /// First day of the following period. `nil` while the cycle is still running.
    let nextStart: CalendarDay?
    /// Days with bleeding that fall outside the period.
    var bleedingBetweenPeriods: [CalendarDay] = []
    /// Left out of averages and predictions by the user.
    var isExcluded = false

    var id: CalendarDay {
        start
    }

    var length: Int? {
        nextStart.map { $0 - start }
    }

    var periodLength: Int {
        periodEnd - start + 1
    }

    /// Day 1 is the first day of the period.
    func cycleDay(of day: CalendarDay) -> Int {
        day - start + 1
    }

    func contains(_ day: CalendarDay) -> Bool {
        day >= start && (nextStart.map { day < $0 } ?? true)
    }
}

nonisolated enum CyclePhase: String, CaseIterable, Sendable {
    case period
    case follicular
    case ovulation
    case luteal
}

/// Values the user can set by hand. They fill in until there are enough logged cycles to average.
nonisolated struct CycleDefaults: Equatable, Sendable {
    var cycleLength = 28
    var periodLength = 5
    var lutealLength = 14

    static let cycleLengthRange = 20 ... 60
    static let periodLengthRange = 1 ... 10
    static let lutealLengthRange = 10 ... 17
}

nonisolated struct CycleStatistics: Equatable, Sendable {
    /// Lengths the averages use, oldest first.
    var usedLengths: [Int] = []
    /// Lengths left out because they look like a period nobody logged.
    var skippedLengths: [Int] = []
    var cycleLength = 28
    var periodLength = 5
    /// How many days early or late the next period could reasonably be.
    var spread = 4

    var shortest: Int? {
        usedLengths.min()
    }

    var longest: Int? {
        usedLengths.max()
    }

    var variation: Int? {
        guard let shortest, let longest, usedLengths.count >= 2 else { return nil }
        return longest - shortest
    }

    /// FIGO counts cycles as regular while the shortest and longest are within about 7 to 9 days.
    var isIrregular: Bool {
        usedLengths.count >= 3 && (variation ?? 0) > 9
    }
}

/// What an ovulation estimate rests on, from weakest to strongest.
nonisolated enum OvulationBasis: Equatable, Sendable {
    case calendar
    case ovulationTest
    case temperature
}

nonisolated struct PredictedCycle: Equatable, Identifiable, Sendable {
    let periodStart: CalendarDay
    let periodLength: Int
    let spread: Int
    let ovulation: CalendarDay
    let basis: OvulationBasis

    var id: CalendarDay {
        periodStart
    }

    var period: ClosedRange<CalendarDay> {
        periodStart ... periodStart + (periodLength - 1)
    }

    /// The likely range for the first day of the period.
    var startRange: ClosedRange<CalendarDay> {
        periodStart - spread ... periodStart + spread
    }

    /// The five days before ovulation, the day itself, and one day after because the date is an estimate.
    var fertileWindow: ClosedRange<CalendarDay> {
        ovulation - 5 ... ovulation + 1
    }
}

nonisolated struct CycleForecast: Equatable, Sendable {
    /// The next periods, soonest first. `ovulation` belongs to the cycle that ends when the period starts.
    var upcoming: [PredictedCycle] = []
    /// Days past the expected start, or 0.
    var daysLate = 0

    var next: PredictedCycle? {
        upcoming.first
    }
}

/// Turns logged days into cycles, averages and estimates. It keeps no state and touches no storage.
///
/// The rules and the studies behind them are written up in `CycleOneDocs/predictions.md`.
nonisolated enum CycleEngine {
    /// Bleeding days with up to this many dry days between them belong to the same period.
    static let longestGapInsidePeriod = 2
    /// Bleeding this soon after a period started never starts a new cycle.
    static let shortestCycle = 15
    /// Below this length, a single light day counts as bleeding between periods.
    static let shortestCycleOnThinEvidence = 21
    /// Averages use this many recent cycles.
    static let cyclesInAverage = 6
    /// With no period for this long, a forecast from the last one means nothing.
    static let staleAfterDays = 90

    // MARK: - Cycles

    private struct Episode {
        var days: [CalendarDay]
        var hasHeavyDay: Bool
    }

    static func cycles(
        from observations: [DayObservation],
        excluding excludedStarts: Set<CalendarDay> = []
    ) -> [CycleSpan] {
        let bleeding = observations.filter(\.isBleeding).sorted { $0.day < $1.day }

        var episodes: [Episode] = []
        for observation in bleeding {
            if let last = episodes.last?.days.last, observation.day - last <= longestGapInsidePeriod + 1 {
                episodes[episodes.count - 1].days.append(observation.day)
                episodes[episodes.count - 1].hasHeavyDay = episodes[episodes.count - 1].hasHeavyDay
                    || observation.isHeavyBleeding
            } else {
                episodes.append(Episode(days: [observation.day], hasHeavyDay: observation.isHeavyBleeding))
            }
        }

        var periods: [Episode] = []
        var between: [Int: [CalendarDay]] = [:]
        for episode in episodes {
            if let current = periods.last, !startsCycle(episode, after: current.days[0]) {
                between[periods.count - 1, default: []] += episode.days
            } else {
                periods.append(episode)
            }
        }

        return periods.indices.map { index in
            let days = periods[index].days
            return CycleSpan(
                start: days[0],
                periodEnd: days[days.count - 1],
                nextStart: index + 1 < periods.count ? periods[index + 1].days[0] : nil,
                bleedingBetweenPeriods: between[index] ?? [],
                isExcluded: excludedStarts.contains(days[0])
            )
        }
    }

    private static func startsCycle(_ episode: Episode, after previousStart: CalendarDay) -> Bool {
        let gap = episode.days[0] - previousStart
        if gap < shortestCycle {
            return false
        }
        return gap >= shortestCycleOnThinEvidence || episode.days.count >= 2 || episode.hasHeavyDay
    }

    // MARK: - Averages

    static func statistics(for cycles: [CycleSpan], defaults: CycleDefaults = CycleDefaults()) -> CycleStatistics {
        let counted = cycles.filter { !$0.isExcluded }
        let recent = Array(counted.compactMap(\.length).suffix(cyclesInAverage))
        let middle = median(of: recent)
        // A cycle half again as long as usual is most often a period that wasn't logged.
        let used = recent.filter { Double($0) <= middle * 1.5 }

        var result = CycleStatistics()
        result.usedLengths = used
        result.skippedLengths = recent.filter { Double($0) > middle * 1.5 }
        result.cycleLength = used.isEmpty ? defaults.cycleLength : roundedMean(of: used)

        // The current period may still be running, so it counts only once the cycle has moved on.
        let periods = counted.filter { $0.nextStart != nil }.suffix(cyclesInAverage).map(\.periodLength)
        result.periodLength = periods.isEmpty ? defaults.periodLength : roundedMean(of: periods)
        result.spread = spread(of: used)
        return result
    }

    static func median(of values: [Int]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2)
            ? Double(sorted[middle - 1] + sorted[middle]) / 2
            : Double(sorted[middle])
    }

    private static func roundedMean(of values: [Int]) -> Int {
        Int((Double(values.reduce(0, +)) / Double(values.count)).rounded())
    }

    private static func spread(of lengths: [Int]) -> Int {
        guard lengths.count >= 2 else { return 4 }
        let mean = Double(lengths.reduce(0, +)) / Double(lengths.count)
        let variance = lengths.map { pow(Double($0) - mean, 2) }.reduce(0, +) / Double(lengths.count - 1)
        let floor = lengths.count < 4 ? 2 : 1
        return min(max(Int(variance.squareRoot().rounded(.up)), floor), 10)
    }

    // MARK: - Forecast

    static func forecast(
        cycles: [CycleSpan],
        observations: [DayObservation],
        today: CalendarDay,
        defaults: CycleDefaults = CycleDefaults(),
        count: Int = 6
    ) -> CycleForecast {
        guard let current = cycles.last, today - current.start < staleAfterDays else { return CycleForecast() }

        let averages = statistics(for: cycles, defaults: defaults)
        let evidence = ovulationEvidence(in: current, observations: observations)

        var start = current.start + averages.cycleLength
        if let evidence {
            // Once ovulation shows up in the body signs, the second half of the cycle is the better guide.
            start = evidence.day + defaults.lutealLength
        }

        var forecast = CycleForecast()
        forecast.daysLate = max(0, today - start)
        forecast.upcoming.append(PredictedCycle(
            periodStart: start,
            periodLength: averages.periodLength,
            spread: averages.spread,
            ovulation: evidence?.day ?? start - defaults.lutealLength,
            basis: evidence?.basis ?? .calendar
        ))

        // When a period is late, the ones after it move back with it.
        let anchor = max(start, today)
        for index in 1 ..< max(count, 1) {
            let later = anchor + averages.cycleLength * index
            let widened = Double(averages.spread) * Double(index + 1).squareRoot()
            forecast.upcoming.append(PredictedCycle(
                periodStart: later,
                periodLength: averages.periodLength,
                spread: min(Int(widened.rounded()), 14),
                ovulation: later - defaults.lutealLength,
                basis: .calendar
            ))
        }
        return forecast
    }

    // MARK: - Ovulation

    static func ovulationEvidence(
        in cycle: CycleSpan,
        observations: [DayObservation]
    ) -> (day: CalendarDay, basis: OvulationBasis)? {
        let inCycle = observations.filter { cycle.contains($0.day) }.sorted { $0.day < $1.day }

        if let shift = temperatureShift(in: inCycle) {
            return (shift.firstHighDay - 1, .temperature)
        }
        if let positive = inCycle.last(where: \.hasPositiveOvulationTest) {
            return (positive.day + 1, .ovulationTest)
        }
        return nil
    }

    struct TemperatureShift: Equatable, Sendable {
        let firstHighDay: CalendarDay
        /// The highest of the six readings before the rise.
        let coverline: Double
    }

    /// The "three over six" rule: three readings in a row above the six before them,
    /// with the third at least 0.2 °C higher.
    static func temperatureShift(in observations: [DayObservation]) -> TemperatureShift? {
        let readings = observations.compactMap { observation in
            observation.temperature.map { (day: observation.day, value: $0) }
        }
        guard readings.count >= 9 else { return nil }

        for index in 6 ... readings.count - 3 {
            let coverline = readings[index - 6 ..< index].map(\.value).max() ?? 0
            let highs = readings[index ..< index + 3]
            // Readings spread over more than a few days don't show a sustained rise.
            let isTight = readings[index + 2].day - readings[index].day <= 4
            let isRaised = highs.allSatisfy { $0.value > coverline }
            if isTight, isRaised, readings[index + 2].value - coverline >= 0.2 - 0.0001 {
                return TemperatureShift(firstHighDay: readings[index].day, coverline: coverline)
            }
        }
        return nil
    }

    // MARK: - Phases

    static func phase(
        on day: CalendarDay,
        cycles: [CycleSpan],
        forecast: CycleForecast,
        statistics: CycleStatistics,
        lutealLength: Int
    ) -> CyclePhase? {
        guard let cycle = cycles.last(where: { $0.contains(day) }) else { return nil }

        let ovulation: CalendarDay
        if let nextStart = cycle.nextStart {
            ovulation = nextStart - lutealLength
        } else if let next = forecast.next {
            ovulation = next.ovulation
        } else {
            return nil
        }

        // A period that has only just started is expected to run its usual length.
        let periodEnd = cycle.nextStart == nil
            ? max(cycle.periodEnd, cycle.start + (statistics.periodLength - 1))
            : cycle.periodEnd
        if day <= periodEnd {
            return .period
        }
        if (ovulation - 1 ... ovulation + 1).contains(day) {
            return .ovulation
        }
        return day < ovulation ? .follicular : .luteal
    }
}
