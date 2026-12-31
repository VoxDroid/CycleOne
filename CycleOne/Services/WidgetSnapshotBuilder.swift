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
        snapshot.hidesDetails = store.settings.hidesWidgetDetails
        snapshot.ringLabel = L10n.string("widget.ring_label")
        snapshot.placeholder = store.situation.pausesEstimates
            ? store.situation.title
            : L10n.string("widget.placeholder")
        if snapshot.hidesDetails { snapshot.placeholder = "CycleOne" }
        guard let cycle = store.currentCycle, let ring = CycleSummary.ring(for: store) else { return snapshot }

        snapshot.ring = ring
        // Past this day the last period says nothing any more, in the app as well as here.
        let stale = cycle.start + CycleEngine.staleAfterDays(cycleLength: store.statistics.cycleLength)
        snapshot.days = (0 ..< daysAhead).map { store.today + $0 }.filter { $0 < stale }.map { day in
            WidgetSnapshot.Day(
                day: day,
                title: L10n.format("today.cycle_day", cycle.cycleDay(of: day)),
                detail: CycleSummary.words(for: store.moment(on: day)),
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
        guard let cycle = store.currentCycle, !cycle.isPaused, !store.situation.pausesEstimates else { return nil }
        let periodLength = store.periodEnd(of: cycle) - cycle.start + 1
        guard let next = store.forecast.next else {
            // Without estimates the ring still shows how far the cycle has come.
            let usual = store.statistics.cycleLength
            guard !store.settings.showsPredictions,
                  store.today - cycle.start < CycleEngine.staleAfterDays(cycleLength: usual)
            else { return nil }
            return RingModel(length: usual, periodLength: periodLength)
        }

        var ring = RingModel(length: max(next.periodStart - cycle.start, 1), periodLength: periodLength)
        if store.showsFertility {
            ring.fertileStart = next.ovulation.window.lowerBound - cycle.start
            ring.fertileEnd = next.ovulation.window.upperBound - cycle.start
            ring.ovulation = next.ovulation.day - cycle.start
        }
        return ring
    }

    /// "Period likely in 16 days", "Period may start any day", "Period 6 days late".
    static func words(for moment: CycleMoment) -> String {
        switch moment {
        case let .period(day): L10n.format("today.period_day", day)
        case let .before(days): L10n.counted("today.due_in", days)
        case .dueToday: L10n.string("today.due_today")
        case .anyDay: L10n.string("today.any_day")
        case let .late(days): L10n.counted("today.late", days)
        case .unknown: ""
        }
    }

    /// What the day is about: "Fertile days", "Likely ovulation", or the phase.
    static func headline(for day: CalendarDay, in store: CycleStore) -> (text: String, kind: Kind)? {
        let phase = store.phase(on: day)
        if phase == .period {
            return (L10n.string("phase.period"), .period)
        }
        guard store.showsFertility else { return nil }
        if store.isOvulation(day) {
            return (L10n.string("today.likely_ovulation"), .fertile)
        }
        if store.isFertile(day) {
            return (L10n.string("today.fertile_days"), .fertile)
        }
        return phase.map { ($0 == .ovulation ? L10n.string("today.fertile_days") : $0.title, .plain) }
    }

    enum Kind: Equatable {
        case period
        case fertile
        case plain
    }
}
