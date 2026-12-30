//
//  PatternFinder.swift
//  CycleOne
//

import Foundation

/// How often something was logged on each day of the cycle.
struct SymptomPattern: Equatable, Identifiable {
    let id: String
    /// Total days it was logged.
    let count: Int
    /// Share of cycles with the symptom on each cycle day, starting at day 1.
    let frequencyByDay: [Double]
    /// How many completed or running cycles have it at least once.
    let cyclesWithIt: Int

    /// The stretch of days that holds the middle half of all entries.
    let usualDays: ClosedRange<Int>
}

struct ExpectedSymptom: Equatable, Identifiable {
    let id: String
    /// Logged around this day in this many of the cycles looked at.
    let hits: Int
    let cycles: Int
}

enum PatternFinder {
    static let cyclesConsidered = 6

    static func patterns(entries: [CalendarDay: DayEntry], cycles: [CycleSpan], length: Int) -> [SymptomPattern] {
        var daysByID: [String: [Int]] = [:]
        var cyclesByID: [String: Set<CalendarDay>] = [:]
        for entry in entries.values {
            guard let cycle = cycles.last(where: { $0.contains(entry.day) }) else { continue }
            for id in entry.symptoms {
                daysByID[id, default: []].append(cycle.cycleDay(of: entry.day))
                cyclesByID[id, default: []].insert(cycle.start)
            }
        }

        return daysByID.map { id, days in
            let sorted = days.sorted()
            var tally = [Double](repeating: 0, count: length)
            for day in days where day <= length {
                tally[day - 1] += 1
            }
            return SymptomPattern(
                id: id,
                count: days.count,
                frequencyByDay: tally.map { $0 / Double(cycles.count) },
                cyclesWithIt: cyclesByID[id]?.count ?? 0,
                usualDays: sorted[sorted.count / 4] ... sorted[(sorted.count * 3) / 4]
            )
        }
        .sorted { ($1.count, $0.id) < ($0.count, $1.id) }
    }

    /// Symptoms that keep showing up around this point of the cycle.
    ///
    /// Late in a cycle the days are counted back from the next period, because that end of the cycle
    /// varies least from month to month.
    static func expected(
        on day: CalendarDay,
        entries: [CalendarDay: DayEntry],
        cycles: [CycleSpan],
        nextStart: CalendarDay?
    ) -> [ExpectedSymptom] {
        guard let current = cycles.last(where: { $0.contains(day) }) else { return [] }
        let past = cycles.filter { $0.nextStart != nil && $0.start < current.start }.suffix(cyclesConsidered)
        guard past.count >= 3 else { return [] }

        let daysLeft = nextStart.map { $0 - day }
        var hits: [String: Int] = [:]
        for cycle in past {
            var match = cycle.start + (day - current.start)
            if let daysLeft, (1 ... 10).contains(daysLeft), let end = cycle.nextStart {
                match = end - daysLeft
            }
            let around = (-1 ... 1).map { match + $0 }.filter(cycle.contains)
            let found = around.reduce(into: Set<String>()) { $0.formUnion(entries[$1]?.symptoms ?? []) }
            found.forEach { hits[$0, default: 0] += 1 }
        }

        return hits
            .filter { $0.value * 2 >= past.count && $0.value >= 2 }
            .map { ExpectedSymptom(id: $0.key, hits: $0.value, cycles: past.count) }
            .sorted { ($1.hits, $0.id) < ($0.hits, $1.id) }
    }

    /// Average pain on each day of the cycle, for the days that have any entries.
    static func painByDay(entries: [CalendarDay: DayEntry], cycles: [CycleSpan], length: Int) -> [(
        day: Int,
        pain: Double
    )] {
        var values: [Int: [Int]] = [:]
        for entry in entries.values {
            guard let cycle = cycles.last(where: { $0.contains(entry.day) }) else { continue }
            values[cycle.cycleDay(of: entry.day), default: []].append(entry.pain)
        }
        return values.filter { $0.key <= length }
            .map { (day: $0.key, pain: Double($0.value.reduce(0, +)) / Double($0.value.count)) }
            .sorted { $0.day < $1.day }
    }

    static func moodCounts(entries: [CalendarDay: DayEntry]) -> [(mood: Mood, count: Int)] {
        let counts = Dictionary(grouping: entries.values.compactMap(\.mood)) { $0 }.mapValues(\.count)
        return Mood.allCases.compactMap { mood in counts[mood].map { (mood: mood, count: $0) } }
    }
}
