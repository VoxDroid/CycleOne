//
//  WidgetSnapshot.swift
//  CycleOne
//

import Foundation

/// The little a widget needs, written by the app each time something changes.
///
/// The words are already in the language picked in the app, so the widget never has to look up settings or logs.
nonisolated struct WidgetSnapshot: Codable, Equatable, Sendable {
    struct Day: Codable, Equatable, Sendable {
        let day: CalendarDay
        /// "Day 12"
        let title: String
        /// "Period likely in 16 days"
        let detail: String
        /// The cycle day on its own, for the smallest places.
        let short: String
        /// Counted from 0 at the start of the cycle.
        let offset: Int
    }

    var ring: RingModel?
    var days: [Day] = []
    /// Shown before anything is logged, or when the app hasn't been opened for a long time.
    var placeholder = ""
    /// Shows the ring and nothing else.
    var hidesDetails = false
    /// What VoiceOver calls the ring when the words are hidden.
    var ringLabel = ""

    func day(on day: CalendarDay) -> Day? {
        days.first { $0.day == day }
    }

    /// Made-up data for the widget gallery.
    static let sample = WidgetSnapshot(
        ring: RingModel(length: 28, periodLength: 5, fertileStart: 9, fertileEnd: 15, ovulation: 14),
        days: [Day(day: CalendarDay(number: 0), title: "12", detail: "", short: "12", offset: 11)]
    )
}

/// Where the app and the widget meet: one small value in the shared app group.
nonisolated struct WidgetSnapshotStore: Sendable {
    static let suiteName = "group.drei.CycleOne"
    static let shared = WidgetSnapshotStore(suiteName: suiteName)
    private static let key = "widgetSnapshot"

    let suiteName: String

    private var defaults: UserDefaults? {
        UserDefaults(suiteName: suiteName)
    }

    func write(_ snapshot: WidgetSnapshot) {
        guard snapshot != read() else { return }
        defaults?.set(try? JSONEncoder().encode(snapshot), forKey: Self.key)
        WidgetRefresher.refresh()
    }

    func read() -> WidgetSnapshot? {
        defaults?.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) }
    }
}
