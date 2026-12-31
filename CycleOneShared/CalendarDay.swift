//
//  CalendarDay.swift
//  CycleOne
//

import Foundation

/// A calendar day with no time and no time zone.
///
/// Logs belong to a day, not to an instant. Storing them as midnight in whatever zone the phone was in
/// moves them to the wrong day after a flight, so every cycle calculation runs on this type instead.
/// `number` counts days since 1 January 1970 in the Gregorian calendar.
nonisolated struct CalendarDay: Hashable, Comparable, Codable, Sendable, Identifiable {
    let number: Int

    var id: Int {
        number
    }

    init(number: Int) {
        self.number = number
    }

    init(_ date: Date, timeZone: TimeZone = .current) {
        let seconds = date.timeIntervalSince1970 + Double(timeZone.secondsFromGMT(for: date))
        number = Int((seconds / 86400).rounded(.down))
    }

    init(year: Int, month: Int, day: Int) {
        // Days-from-civil, as described by Howard Hinnant: years start in March so leap days come last.
        let shiftedYear = month <= 2 ? year - 1 : year
        let era = Int((Double(shiftedYear) / 400).rounded(.down))
        let yearOfEra = shiftedYear - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        number = era * 146_097 + dayOfEra - 719_468
    }

    /// Reads a midnight stored by CycleOne 1.0, which may have been written in another time zone.
    /// Rounding to the nearest midnight recovers the intended day for zones up to 12 hours away.
    init(legacyMidnight date: Date, timeZone: TimeZone = .current) {
        self.init(date.addingTimeInterval(12 * 3600), timeZone: timeZone)
    }

    static var today: CalendarDay {
        CalendarDay(Date())
    }

    static func < (lhs: CalendarDay, rhs: CalendarDay) -> Bool {
        lhs.number < rhs.number
    }

    static func + (lhs: CalendarDay, rhs: Int) -> CalendarDay {
        CalendarDay(number: lhs.number + rhs)
    }

    static func += (lhs: inout CalendarDay, rhs: Int) {
        lhs = CalendarDay(number: lhs.number + rhs)
    }

    static func - (lhs: CalendarDay, rhs: Int) -> CalendarDay {
        CalendarDay(number: lhs.number - rhs)
    }

    static func - (lhs: CalendarDay, rhs: CalendarDay) -> Int {
        lhs.number - rhs.number
    }

    struct Parts {
        let year: Int
        let month: Int
        let day: Int
    }

    var components: Parts {
        let shifted = number + 719_468
        let era = Int((Double(shifted) / 146_097).rounded(.down))
        let dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let monthIndex = (5 * dayOfYear + 2) / 153
        let month = monthIndex < 10 ? monthIndex + 3 : monthIndex - 9
        let year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
        return Parts(year: year, month: month, day: dayOfYear - (153 * monthIndex + 2) / 5 + 1)
    }

    /// 1 is Sunday and 7 is Saturday, like `Calendar`.
    var weekday: Int {
        let offset = (number + 4) % 7
        return (offset < 0 ? offset + 7 : offset) + 1
    }

    /// Noon on this day, which stays on the same day whatever daylight saving does.
    func date(in timeZone: TimeZone = .current) -> Date {
        let noon = Double(number) * 86400 + 12 * 3600
        let guess = Date(timeIntervalSince1970: noon)
        return guess.addingTimeInterval(-Double(timeZone.secondsFromGMT(for: guess)))
    }

    /// The first moment of this day, as CycleOne 1.0 stored it.
    func midnight(in timeZone: TimeZone = .current) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.startOfDay(for: date(in: timeZone))
    }

    /// `2026-12-31`, the same in every language.
    var isoString: String {
        let parts = components
        return String(format: "%04d-%02d-%02d", parts.year, parts.month, parts.day)
    }

    init?(isoString: String) {
        let parts = isoString.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1 ... 12).contains(parts[1]), (1 ... 31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
        guard self.isoString == isoString else { return nil }
    }

    func formatted(_ style: Date.FormatStyle, locale: Locale) -> String {
        // Phones set to the Buddhist or Japanese calendar would show another year than the rest of the app.
        var style = style.locale(locale)
        style.calendar = Calendar(identifier: .gregorian)
        return date().formatted(style)
    }
}

/// A calendar month, used by the month grid and the year view.
nonisolated struct CalendarMonth: Hashable, Comparable, Sendable, Identifiable {
    let year: Int
    let month: Int

    var id: Int {
        year * 12 + month - 1
    }

    init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    init(containing day: CalendarDay) {
        let parts = day.components
        self.init(year: parts.year, month: parts.month)
    }

    static func < (lhs: CalendarMonth, rhs: CalendarMonth) -> Bool {
        lhs.id < rhs.id
    }

    func adding(_ months: Int) -> CalendarMonth {
        let index = id + months
        let year = Int((Double(index) / 12).rounded(.down))
        return CalendarMonth(year: year, month: index - year * 12 + 1)
    }

    var firstDay: CalendarDay {
        CalendarDay(year: year, month: month, day: 1)
    }

    var days: [CalendarDay] {
        let first = firstDay
        return (0 ..< adding(1).firstDay - first).map { first + $0 }
    }

    /// Weeks for a grid. `nil` marks the blanks before the 1st and after the last day.
    func weeks(firstWeekday: Int) -> [[CalendarDay?]] {
        let leading = (firstDay.weekday - firstWeekday + 7) % 7
        var cells: [CalendarDay?] = Array(repeating: nil, count: leading) + days
        cells += Array(repeating: nil, count: (7 - cells.count % 7) % 7)
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0 ..< $0 + 7]) }
    }
}
