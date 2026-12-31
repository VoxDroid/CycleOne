//
//  CycleEngine.swift
//  CycleOne
//

import Foundation

/// Turns logged days into cycles, averages and estimates. It keeps no state and touches no storage.
///
/// The rules and the studies behind them are written up in `CycleOneDocs/predictions.md`.
nonisolated enum CycleEngine {
    /// Bleeding days with up to this many dry days between them belong to the same period.
    static let longestGapInsidePeriod = 2
    /// Bleeding this soon after a period started never starts a new cycle.
    static let shortestCycle = 15
    /// Below this length, a day or two of light flow counts as bleeding between periods.
    static let shortestCycleOnThinEvidence = 21
    /// Averages use this many recent cycles.
    static let cyclesInAverage = 6
    /// A cycle this many times the usual length is most often a period nobody logged.
    static let missedPeriodFactor = 1.75
    /// Bleeding for longer than this is looked at as something else than one period.
    static let longestPeriod = 10
    /// Ovulation isn't placed before this day of a cycle.
    static let earliestOvulationDay = 8

    // MARK: - Cycles

    private struct Episode {
        var days: [CalendarDay]
        var hasHeavyDay: Bool

        /// One or two light days. Often spotting that somebody logged as light flow.
        var isThin: Bool {
            days.count <= 2 && !hasHeavyDay
        }
    }

    static func cycles(
        from observations: [DayObservation],
        excluding excludedStarts: Set<CalendarDay> = [],
        confirmed confirmedStarts: Set<CalendarDay> = [],
        pauses: [ClosedRange<CalendarDay>] = []
    ) -> [CycleSpan] {
        let episodes = episodes(in: observations)
        var periods: [Episode] = []
        var between: [Int: [CalendarDay]] = [:]
        for (index, episode) in episodes.enumerated() {
            if startsCycle(episode, after: periods.last?.days[0], before: episodes[(index + 1)...]) {
                periods.append(episode)
            } else {
                between[periods.count - 1, default: []] += episode.days
            }
        }

        let spotting = observations.filter(\.isSpotting).map(\.day)
        let noFlow = observations.filter(\.saidNoFlow).map(\.day)
        return periods.indices.map { index in
            let days = periods[index].days
            let start = days[0]
            let end = days[days.count - 1]
            let next = index + 1 < periods.count ? periods[index + 1].days[0] : nil
            let last = next.map { $0 - 1 }
            // A little spotting right after a period or just before the next one is ordinary.
            let spots = spotting.filter { $0 > end + 2 && $0 < (next.map { $0 - 3 } ?? CalendarDay(number: .max)) }
            return CycleSpan(
                start: start,
                periodEnd: end,
                nextStart: next,
                bleedingBetweenPeriods: ((between[index] ?? []) + spots).sorted(),
                isPeriodOver: noFlow.contains { $0 > end && $0 <= end + longestGapInsidePeriod + 1 },
                isExcluded: excludedStarts.contains(start),
                isPaused: pauses.contains { isPause($0, inCycleFrom: start, to: last) },
                isConfirmed: confirmedStarts.contains(start)
            )
        }
    }

    /// A pause that ends while a period is already going on leaves the cycle that starts there alone.
    /// People often say that their period is back a few days after it came.
    private static func isPause(
        _ pause: ClosedRange<CalendarDay>,
        inCycleFrom start: CalendarDay,
        to last: CalendarDay?
    ) -> Bool {
        let overlaps = pause.upperBound >= start && (last.map(\.number) ?? .max) >= pause.lowerBound.number
        let endsRightAway = pause.lowerBound < start && pause.upperBound < start + longestPeriod
        return overlaps && !endsRightAway
    }

    private static func episodes(in observations: [DayObservation]) -> [Episode] {
        var episodes: [Episode] = []
        for observation in observations.filter(\.isBleeding).sorted(by: { $0.day < $1.day }) {
            if var last = episodes.last,
               observation.day - last.days[last.days.count - 1] <= longestGapInsidePeriod + 1
            {
                last.days.append(observation.day)
                last.hasHeavyDay = last.hasHeavyDay || observation.isHeavyBleeding
                episodes[episodes.count - 1] = last
            } else {
                episodes.append(Episode(days: [observation.day], hasHeavyDay: observation.isHeavyBleeding))
            }
        }
        return episodes
    }

    private static func startsCycle(
        _ episode: Episode,
        after previous: CalendarDay?,
        before later: ArraySlice<Episode>
    ) -> Bool {
        // A day or two of bleeding shortly before a fuller period is a sign of that one, not a period of its own.
        let isEarlySign = episode.days.count <= 2 && later.contains { next in
            next.days[0] - episode.days[0] < shortestCycle
                && (next.days.count > 2 || (next.hasHeavyDay && !episode.hasHeavyDay))
        }
        if isEarlySign {
            return false
        }
        guard let previous else { return true }
        let gap = episode.days[0] - previous
        return gap >= shortestCycleOnThinEvidence || (gap >= shortestCycle && !episode.isThin)
    }

    // MARK: - Averages

    /// - Parameter minimumSpread: For times when cycles are known to vary, such as perimenopause.
    static func statistics(
        for cycles: [CycleSpan],
        defaults: CycleDefaults = CycleDefaults(),
        minimumSpread: Int = 0
    ) -> CycleStatistics {
        let counted = cycles.filter(\.counts)
        let finished = counted.filter { $0.nextStart != nil }.suffix(cyclesInAverage)
        let recent = finished.compactMap(\.length)
        let confirmed = finished.map(\.isConfirmed)
        let missed = Set(likelyMissedPeriods(in: recent).filter { !confirmed[$0] })
        let used = recent.indices.filter { !missed.contains($0) }.map { recent[$0] }

        var result = CycleStatistics()
        result.usedLengths = used
        result.skippedLengths = missed.sorted().map { recent[$0] }
        result.cycleLength = used.isEmpty
            ? defaults.cycleLength
            : Int((Double(used.reduce(0, +)) / Double(used.count)).rounded())

        // The current period may still be running, so it counts only once the cycle has moved on.
        // The median, so that one long bleed doesn't change what's usual.
        let periods = finished.map(\.periodLength)
        result.periodLength = periods.isEmpty ? defaults.periodLength : Int(median(of: periods).rounded())
        result.spread = max(spread(of: used), minimumSpread)
        return result
    }

    /// Positions of the lengths that look like two cycles in one.
    static func likelyMissedPeriods(in lengths: [Int]) -> [Int] {
        let suspects = lengths.indices.filter { index in
            var others = lengths
            others.remove(at: index)
            return !others.isEmpty && Double(lengths[index]) >= median(of: others) * missedPeriodFactor
        }
        // When it happens in more than a third of them, long cycles are simply part of the pattern.
        return lengths.count == 2 || suspects.count * 3 <= lengths.count ? suspects : []
    }

    static func median(of values: [Int]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2)
            ? Double(sorted[middle - 1] + sorted[middle]) / 2
            : Double(sorted[middle])
    }

    /// The standard deviation, but never less than the number of cycles can support.
    private static func spread(of lengths: [Int]) -> Int {
        guard lengths.count >= 2 else { return 4 }
        let mean = Double(lengths.reduce(0, +)) / Double(lengths.count)
        let variance = lengths.map { pow(Double($0) - mean, 2) }.reduce(0, +) / Double(lengths.count - 1)
        let floor = lengths.count < 3 ? 4 : (lengths.count < cyclesInAverage ? 3 : 2)
        return min(max(Int(variance.squareRoot().rounded(.up)), floor), 10)
    }

    // MARK: - Forecast

    /// With no period for this long, a forecast from the last one means nothing.
    static func staleAfterDays(cycleLength: Int) -> Int {
        max(90, cycleLength + 45)
    }

    static func forecast(
        cycles: [CycleSpan],
        observations: [DayObservation],
        today: CalendarDay,
        statistics: CycleStatistics,
        lutealLength: Int = 14,
        count: Int = 13
    ) -> CycleForecast {
        guard let current = cycles.last, !current.isPaused,
              today - current.start < staleAfterDays(cycleLength: statistics.cycleLength)
        else { return CycleForecast() }

        let byCalendar = current.start + statistics.cycleLength
        // Someone who ovulates late has a positive test around the day the period was due.
        let latest = byCalendar + statistics.spread
        let ovulation = ovulationEvidence(in: current, observations: observations, until: latest)
            ?? calendarOvulation(
                before: byCalendar,
                cycleStart: current.start,
                lutealLength: lutealLength,
                spread: statistics.spread
            )
        // Once ovulation shows up in the body signs, the second half of the cycle is the better guide.
        let expected = ovulation.basis == .calendar ? byCalendar : ovulation.day + lutealLength
        let until = expected + statistics.spread

        var forecast = CycleForecast()
        forecast.expectedStart = expected
        forecast.expectedUntil = until
        forecast.daysLate = today > until ? today - expected : 0
        let first = max(expected, today)
        forecast.upcoming.append(PredictedCycle(
            periodStart: first,
            periodLength: statistics.periodLength,
            spread: statistics.spread,
            startRange: max(expected - statistics.spread, min(today, first)) ... max(until, first),
            ovulation: ovulation
        ))

        // When a period is late, the ones after it move back with it.
        for index in 1 ..< max(count, 1) {
            let later = first + statistics.cycleLength * index
            let widened = Double(statistics.spread) * Double(index + 1).squareRoot()
            let spread = min(Int(widened.rounded()), 14)
            forecast.upcoming.append(PredictedCycle(
                periodStart: later,
                periodLength: statistics.periodLength,
                spread: spread,
                startRange: later - spread ... later + spread,
                ovulation: calendarOvulation(
                    before: later,
                    cycleStart: later - statistics.cycleLength,
                    lutealLength: lutealLength,
                    spread: spread
                )
            ))
        }
        return forecast
    }

    // MARK: - Reading a day

    /// The last day the period is expected to run to. While it may still be going on, that's its usual length.
    static func expectedPeriodEnd(of cycle: CycleSpan, today: CalendarDay, usualLength: Int) -> CalendarDay {
        let usualEnd = cycle.start + (usualLength - 1)
        guard cycle.nextStart == nil, !cycle.isPeriodOver, today <= usualEnd else { return cycle.periodEnd }
        return max(cycle.periodEnd, usualEnd)
    }

    static func moment(on day: CalendarDay, cycle: CycleSpan, periodEnd: CalendarDay,
                       forecast: CycleForecast) -> CycleMoment
    {
        if day <= periodEnd {
            return .period(day: cycle.cycleDay(of: day))
        }
        guard let expected = forecast.expectedStart, let until = forecast.expectedUntil else { return .unknown }
        if day < expected {
            return .before(days: expected - day)
        }
        if day == expected {
            return .dueToday
        }
        return day <= until ? .anyDay : .late(days: day - expected)
    }

    /// `nil` when a period is so late that nobody can say which phase it is.
    static func phase(
        on day: CalendarDay,
        periodEnd: CalendarDay,
        ovulation: OvulationEstimate?,
        lastDay: CalendarDay
    ) -> CyclePhase? {
        if day <= periodEnd {
            return .period
        }
        guard let ovulation, day <= lastDay else { return nil }
        if (ovulation.day - 1 ... ovulation.day + 1).contains(day) {
            return .ovulation
        }
        return day < ovulation.day ? .follicular : .luteal
    }
}
