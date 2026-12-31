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

    /// The stretch of days that holds the middle half of all entries. `nil` while there are too few entries
    /// to speak of a habit, or when they're spread over half the cycle.
    let usualDays: ClosedRange<Int>?
}

struct ExpectedSymptom: Equatable, Identifiable {
    let id: String
    /// Logged around this day in this many of the cycles looked at.
    let hits: Int
    let cycles: Int
}

/// One share of the moods logged in a phase.
struct MoodShare: Equatable, Identifiable {
    let mood: Mood
    let count: Int

    var id: Mood {
        mood
    }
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
            var tally = [Double](repeating: 0, count: length)
            for day in days where day <= length {
                tally[day - 1] += 1
            }
            let cyclesWithIt = cyclesByID[id]?.count ?? 0
            return SymptomPattern(
                id: id,
                count: days.count,
                frequencyByDay: tally.map { $0 / Double(cycles.count) },
                cyclesWithIt: cyclesWithIt,
                usualDays: cyclesWithIt >= 2 ? usualDays(of: days, length: length) : nil
            )
        }
        .sorted { ($1.count, $0.id) < ($0.count, $1.id) }
    }

    private static func usualDays(of days: [Int], length: Int) -> ClosedRange<Int>? {
        let sorted = days.sorted()
        guard sorted.count >= 3 else { return nil }
        let range = sorted[sorted.count / 4] ... sorted[(sorted.count * 3) / 4]
        return range.count * 2 <= length ? range : nil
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
        guard let current = cycles.last(where: { $0.contains(day) }), !current.isPaused else { return [] }
        let past = cycles.filter { $0.nextStart != nil && !$0.isPaused && $0.start < current.start }
            .suffix(cyclesConsidered)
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

    /// Average pain on each day of the cycle, for the days where it was answered.
    static func painByDay(
        entries: [CalendarDay: DayEntry],
        cycles: [CycleSpan],
        length: Int
    ) -> [(day: Int, pain: Double)] {
        var values: [Int: [Int]] = [:]
        for entry in entries.values {
            guard let pain = entry.pain, let cycle = cycles.last(where: { $0.contains(entry.day) }) else { continue }
            values[cycle.cycleDay(of: entry.day), default: []].append(pain)
        }
        return values.filter { $0.key <= length }
            .map { (day: $0.key, pain: Double($0.value.reduce(0, +)) / Double($0.value.count)) }
            .sorted { $0.day < $1.day }
    }

    /// The moods logged in each phase, most frequent first. Phases without any are left out.
    static func moods(
        entries: [CalendarDay: DayEntry],
        phase: (CalendarDay) -> CyclePhase?
    ) -> [(phase: CyclePhase, shares: [MoodShare])] {
        var counts: [CyclePhase: [Mood: Int]] = [:]
        for entry in entries.values {
            guard let mood = entry.mood, let phase = phase(entry.day) else { continue }
            counts[phase, default: [:]][mood, default: 0] += 1
        }
        return CyclePhase.allCases.compactMap { phase in
            counts[phase].map { moods in
                (phase, Mood.allCases.compactMap { mood in moods[mood].map { MoodShare(mood: mood, count: $0) } }
                    .sorted { $0.count > $1.count })
            }
        }
    }
}
