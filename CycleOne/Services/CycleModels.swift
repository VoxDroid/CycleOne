//
//  CycleModels.swift
//  CycleOne
//

import Foundation

/// What the engine needs to know about a logged day.
nonisolated struct DayObservation: Equatable, Sendable {
    var day: CalendarDay
    /// Light, medium or heavy flow. Spotting has its own flag.
    var isBleeding = false
    var isHeavyBleeding = false
    var isSpotting = false
    /// The user said there was no bleeding, which says more than an empty day does.
    var saidNoFlow = false
    /// Basal body temperature in degrees Celsius.
    var temperature: Double?
    var hasPositiveOvulationTest = false
}

/// One cycle: from the first day of a period up to the day before the next one.
nonisolated struct CycleSpan: Hashable, Identifiable, Sendable {
    let start: CalendarDay
    /// The last day with bleeding that belongs to the period.
    let periodEnd: CalendarDay
    /// First day of the following period. `nil` while the cycle is still running.
    let nextStart: CalendarDay?
    /// Bleeding and spotting that fall outside the period.
    let bleedingBetweenPeriods: [CalendarDay]
    /// The user said the bleeding had stopped, so the period isn't expected to go on.
    let isPeriodOver: Bool
    /// Left out of averages and estimates by the user.
    let isExcluded: Bool
    /// Overlaps a pregnancy, the time after a birth or another stretch without periods.
    let isPaused: Bool
    /// The user said that it really was one long cycle, not two with a period missing.
    let isConfirmed: Bool

    var id: CalendarDay {
        start
    }

    var length: Int? {
        nextStart.map { $0 - start }
    }

    var periodLength: Int {
        periodEnd - start + 1
    }

    /// Whether the averages use it.
    var counts: Bool {
        !isExcluded && !isPaused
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

    /// FIGO puts the limit at 7 to 9 days depending on age. The app doesn't ask for an age, so it uses 9.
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

nonisolated struct OvulationEstimate: Equatable, Sendable {
    let day: CalendarDay
    let basis: OvulationBasis
    /// Days added on both sides of the fertile window, because a date counted on the calendar can be off.
    let margin: Int
    /// The window never reaches back past the start of its own cycle.
    let earliest: CalendarDay

    /// The five days before ovulation, the day itself and one day after, plus the margin.
    var window: ClosedRange<CalendarDay> {
        max(earliest, day - 5 - margin) ... day + 1 + margin
    }
}

nonisolated struct PredictedCycle: Equatable, Identifiable, Sendable {
    /// The likeliest first day of the period. Never a day that has passed.
    let periodStart: CalendarDay
    let periodLength: Int
    let spread: Int
    /// The likely range for the first day, without the days that have passed.
    let startRange: ClosedRange<CalendarDay>
    /// Belongs to the cycle that ends when this period starts.
    let ovulation: OvulationEstimate

    var id: CalendarDay {
        periodStart
    }

    var period: ClosedRange<CalendarDay> {
        periodStart ... periodStart + (periodLength - 1)
    }
}

nonisolated struct CycleForecast: Equatable, Sendable {
    /// The next periods, soonest first.
    var upcoming: [PredictedCycle] = []
    /// Where the estimate for this cycle points, also when that day has passed.
    var expectedStart: CalendarDay?
    /// The last day that still counts as an ordinary early or late start.
    var expectedUntil: CalendarDay?
    /// Days past the expected start, once the likely range is over. Otherwise 0.
    var daysLate = 0

    var next: PredictedCycle? {
        upcoming.first
    }
}

/// Where a day stands, in the one form every screen, widget and shortcut reads from.
nonisolated enum CycleMoment: Equatable, Sendable {
    /// Day so many of a period, counted from 1.
    case period(day: Int)
    case before(days: Int)
    case dueToday
    /// Past the likeliest day but still inside the ordinary range.
    case anyDay
    case late(days: Int)
    case unknown
}
