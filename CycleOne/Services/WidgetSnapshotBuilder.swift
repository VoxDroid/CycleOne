//
//  WidgetSnapshotBuilder.swift
//  CycleOne
//

import Foundation

enum WidgetSnapshotBuilder {
    /// How far ahead the words are written, for people who don't open the app every week.
    static let daysAhead = 45

    static func snapshot(from store: CycleStore) -> WidgetSnapshot {
        var snapshot = WidgetSnapshot()
        snapshot.placeholder = L10n.string("widget.placeholder")
        snapshot.hidesDetails = store.settings.hidesWidgetDetails
        guard let cycle = store.currentCycle, let ring = CycleSummary.ring(for: store) else { return snapshot }

        snapshot.ring = ring
        snapshot.days = (0 ..< daysAhead).map { offset in
            let day = store.today + offset
            return WidgetSnapshot.Day(
                day: day,
                title: L10n.format("today.cycle_day", cycle.cycleDay(of: day)),
                detail: CycleSummary.countdown(on: day, in: store),
                short: "\(cycle.cycleDay(of: day))",
                offset: day - cycle.start
            )
        }
        return snapshot
    }
}

/// The sentences and shapes that describe where someone is in their cycle.
enum CycleSummary {
    /// `nil` until a period has been logged, or when the last one is too long ago to say anything.
    static func ring(for store: CycleStore) -> RingModel? {
        guard let cycle = store.currentCycle else { return nil }
        guard let next = store.forecast.next else {
            // Without estimates the ring still shows how far the cycle has come.
            let usual = store.statistics.cycleLength
            guard !store.settings.showsPredictions, store.today - cycle.start < CycleEngine.staleAfterDays else {
                return nil
            }
            return RingModel(length: usual, periodLength: cycle.periodLength)
        }

        let length = max(next.periodStart - cycle.start, 1)
        var ring = RingModel(length: length, periodLength: expectedPeriodLength(of: cycle, in: store))
        if store.settings.showsFertility {
            ring.fertileStart = next.fertileWindow.lowerBound - cycle.start
            ring.fertileEnd = next.fertileWindow.upperBound - cycle.start
            ring.ovulation = next.ovulation - cycle.start
        }
        return ring
    }

    /// While a period may still be going on, its usual length is the better guess.
    static func expectedPeriodLength(of cycle: CycleSpan, in store: CycleStore) -> Int {
        let usualEnd = cycle.start + (store.statistics.periodLength - 1)
        return store.today <= usualEnd
            ? max(cycle.periodLength, store.statistics.periodLength)
            : cycle.periodLength
    }

    /// "Period likely in 16 days", "Period may start any day", "Period 3 days late".
    static func countdown(on day: CalendarDay, in store: CycleStore) -> String {
        guard let next = store.forecast.next else { return "" }
        let days = next.periodStart - day
        if let cycle = store.currentCycle, day - cycle.start < expectedPeriodLength(of: cycle, in: store) {
            return L10n.format("today.period_day", cycle.cycleDay(of: day))
        }
        if days < 0 {
            return L10n.counted("today.late", -days)
        }
        return days == 0 ? L10n.string("today.due_today") : L10n.counted("today.due_in", days)
    }
}
