//
//  HealthNotes.swift
//  CycleOne
//

import Foundation

/// Something in the log that official health guidance suggests raising with a doctor or nurse.
///
/// These repeat published thresholds. They don't name a cause, and they never say that everything is fine.
enum HealthNote: Equatable, Identifiable {
    case shortCycles(count: Int)
    case longCycles(count: Int)
    case variableCycles(difference: Int)
    case longPeriods(count: Int)
    case noPeriod(days: Int)
    case bleedingBetweenPeriods(count: Int)
    case severePain(days: Int)

    var id: String {
        key
    }

    private var key: String {
        switch self {
        case .shortCycles: "short_cycles"
        case .longCycles: "long_cycles"
        case .variableCycles: "variable_cycles"
        case .longPeriods: "long_periods"
        case .noPeriod: "no_period"
        case .bleedingBetweenPeriods: "between_periods"
        case .severePain: "severe_pain"
        }
    }

    private var number: Int {
        switch self {
        case let .shortCycles(count), let .longCycles(count), let .longPeriods(count),
             let .bleedingBetweenPeriods(count):
            count
        case let .variableCycles(difference): difference
        case let .noPeriod(days), let .severePain(days): days
        }
    }

    var text: String {
        L10n.format("note.\(key)", number)
    }

    /// Who set the threshold.
    var source: String {
        switch self {
        case .variableCycles: "FIGO, 2018"
        case .longPeriods, .severePain: "MedlinePlus (NIH)"
        default: "NICHD (NIH)"
        }
    }

    var link: URL {
        switch self {
        case .variableCycles: Self.figo
        case .longPeriods, .severePain: Self.medlinePlus
        default: Self.nichd
        }
    }

    private static func page(_ address: StaticString) -> URL {
        URL(string: "\(address)") ?? URL(fileURLWithPath: "/")
    }

    static let figo = page("https://doi.org/10.1002/ijgo.12666")
    static let medlinePlus = page("https://medlineplus.gov/ency/article/007496.htm")
    static let nichd = page("https://www.nichd.nih.gov/health/topics/menstruation/conditioninfo/irregularities")

    static func notes(for cycles: [CycleSpan], entries: [CalendarDay: DayEntry], today: CalendarDay) -> [HealthNote] {
        let recent = cycles.filter { $0.nextStart != nil && !$0.isExcluded }.suffix(CycleEngine.cyclesInAverage)
        let lengths = recent.compactMap(\.length)
        var notes: [HealthNote] = []

        if let current = cycles.last, today - current.start >= CycleEngine.staleAfterDays {
            notes.append(.noPeriod(days: today - current.start))
        }

        let short = lengths.filter { $0 < 21 }.count
        if short >= 2 {
            notes.append(.shortCycles(count: short))
        }
        // One long gap is more often a period that wasn't logged.
        let long = lengths.filter { $0 > 35 }.count
        if long >= 2 {
            notes.append(.longCycles(count: long))
        }
        if lengths.count >= 3, let shortest = lengths.min(), let longest = lengths.max(), longest - shortest > 9 {
            notes.append(.variableCycles(difference: longest - shortest))
        }

        let longPeriods = recent.filter { $0.periodLength > 7 }.count
        if longPeriods >= 2 {
            notes.append(.longPeriods(count: longPeriods))
        }
        let between = recent.filter { !$0.bleedingBetweenPeriods.isEmpty }.count
        if between >= 2 {
            notes.append(.bleedingBetweenPeriods(count: between))
        }
        let severe = entries.values.filter { $0.pain >= 8 && today - $0.day <= 90 }.count
        if severe >= 2 {
            notes.append(.severePain(days: severe))
        }
        return notes
    }
}
