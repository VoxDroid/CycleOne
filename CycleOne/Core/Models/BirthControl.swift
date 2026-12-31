//
//  BirthControl.swift
//  CycleOne
//

import Foundation

// Raw values are stored in Core Data and in backups. Never rename them.

enum BirthControlMethod: String, CaseIterable, Identifiable {
    case pill
    case patch
    case ring
    case injection
    case implant
    case hormonalIUD = "hormonal_iud"
    case copperIUD = "copper_iud"

    var id: String {
        rawValue
    }

    var title: String {
        L10n.string("method.\(rawValue)")
    }

    /// Hormones usually stop or shift ovulation, so a fertile window worked out from the calendar means nothing.
    var isHormonal: Bool {
        self != .copperIUD
    }

    /// Choices for how often something has to be done. The first one is the usual one.
    /// For the pill it's how many days of each 28 are pills, for the injection the weeks between two.
    var rhythms: [Int] {
        switch self {
        case .pill: [21, 24, 28]
        case .injection: [12, 13, 8]
        case .patch, .ring, .implant, .hormonalIUD, .copperIUD: []
        }
    }

    /// Whether there's something to tick off.
    var hasRoutine: Bool {
        switch self {
        case .pill, .patch, .ring, .injection: true
        case .implant, .hormonalIUD, .copperIUD: false
        }
    }
}

/// A birth control method in use, with the days something has to be done. The person sets every date;
/// the app only counts.
struct BirthControlPlan: Equatable, Identifiable {
    /// What has to be done on a day.
    enum Step: String {
        case takePill = "take_pill"
        case newPatch = "new_patch"
        case removePatch = "remove_patch"
        case insertRing = "insert_ring"
        case removeRing = "remove_ring"
        case injection
        case replace

        var title: String {
            L10n.string("birth_control.\(rawValue)")
        }
    }

    var id = UUID()
    var method: BirthControlMethod
    /// First day of a pack, patch or ring, or the day of an injection or insertion.
    var start: CalendarDay
    /// The last day it was in use. `nil` while it still is.
    var end: CalendarDay?
    var rhythm: Int
    /// When an implant or IUD should come out, if the person set it.
    var replaceOn: CalendarDay?
    var minutes = 9 * 60
    var isReminderOn = true

    static let packLength = 28

    init(method: BirthControlMethod, start: CalendarDay) {
        self.method = method
        self.start = start
        rhythm = method.rhythms.first ?? 0
    }

    /// 1 to 28 inside a pack, or inside the four weeks of a patch or ring.
    func packDay(on day: CalendarDay) -> Int {
        let offset = (day - start) % Self.packLength
        return (offset + Self.packLength) % Self.packLength + 1
    }

    /// True on the days of a pack without pills, and in the week without a patch or ring.
    func isBreak(on day: CalendarDay) -> Bool {
        switch method {
        case .pill: packDay(on: day) > rhythm
        case .patch, .ring: packDay(on: day) > 21
        case .injection, .implant, .hormonalIUD, .copperIUD: false
        }
    }

    /// - Parameter lastInjection: The latest day an injection was ticked off, which moves the next one.
    func step(on day: CalendarDay, lastInjection: CalendarDay? = nil) -> Step? {
        guard day >= start else { return nil }
        switch method {
        case .pill:
            return isBreak(on: day) ? nil : .takePill
        case .patch:
            return [1: .newPatch, 8: .newPatch, 15: .newPatch, 22: .removePatch][packDay(on: day)]
        case .ring:
            return [1: .insertRing, 22: .removeRing][packDay(on: day)]
        case .injection:
            let anchor = max(lastInjection ?? start, start)
            return day > anchor && (day - anchor).isMultiple(of: rhythm * 7) ? .injection : nil
        case .implant, .hormonalIUD, .copperIUD:
            return day == replaceOn ? .replace : nil
        }
    }

    /// The next day with something to do, counting `day` itself.
    func nextStep(from day: CalendarDay, lastInjection: CalendarDay? = nil) -> (day: CalendarDay, step: Step)? {
        if let replaceOn, !method.hasRoutine {
            return replaceOn >= day ? (replaceOn, .replace) : nil
        }
        // The longest gap between two steps is an injection every 13 weeks.
        for candidate in (0 ... 13 * 7).map({ day + $0 }) {
            if let step = step(on: candidate, lastInjection: lastInjection) {
                return (candidate, step)
            }
        }
        return nil
    }
}
