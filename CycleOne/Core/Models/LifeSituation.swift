//
//  LifeSituation.swift
//  CycleOne
//

import Foundation

// Raw values are stored in Core Data and in backups. Never rename them.

/// What someone uses the app for right now. It decides which estimates make sense.
enum LifeSituation: String, CaseIterable, Identifiable {
    case tracking
    case conceiving
    case pregnant
    case postpartum
    case perimenopause
    case noPeriods = "no_periods"

    var id: String {
        rawValue
    }

    var title: String {
        L10n.string("situation.\(rawValue)")
    }

    var about: String {
        L10n.string("situation.\(rawValue).about")
    }

    /// No period is expected, so nothing is estimated and the cycle around it stays out of the averages.
    var pausesEstimates: Bool {
        switch self {
        case .pregnant, .postpartum, .noPeriods: true
        case .tracking, .conceiving, .perimenopause: false
        }
    }

    /// Cycles that move by a week or more are an ordinary part of perimenopause.
    var minimumSpread: Int {
        self == .perimenopause ? 7 : 0
    }
}

/// From this day on the situation is this one, until the next change.
struct LifeStageItem: Equatable, Identifiable {
    var id = UUID()
    let situation: LifeSituation
    let start: CalendarDay
    /// `false` for a pregnancy that was entered without its first day, so there are no weeks to count.
    var isDateKnown = true

    /// The stretches without estimates. The one that still goes on runs to the end of time.
    static func pauses(in stages: [LifeStageItem]) -> [ClosedRange<CalendarDay>] {
        stages.indices.compactMap { index in
            guard stages[index].situation.pausesEstimates else { return nil }
            let end = index + 1 < stages.count ? stages[index + 1].start - 1 : CalendarDay(number: Int(Int32.max))
            return end >= stages[index].start ? stages[index].start ... end : nil
        }
    }
}

/// How far a pregnancy is, counted from the first day of the last period the way clinics do.
struct PregnancyProgress: Equatable {
    /// 280 days, or 40 weeks. See the Medical sources page.
    static let length = 280

    let start: CalendarDay
    let day: CalendarDay

    private var elapsed: Int {
        max(day - start, 0)
    }

    var weeks: Int {
        elapsed / 7
    }

    var days: Int {
        elapsed % 7
    }

    var dueDay: CalendarDay {
        start + Self.length
    }

    var fraction: Double {
        min(Double(elapsed) / Double(Self.length), 1)
    }
}
