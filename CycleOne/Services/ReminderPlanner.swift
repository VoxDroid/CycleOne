//
//  ReminderPlanner.swift
//  CycleOne
//

import Foundation

struct PlannedReminder: Equatable {
    let id: String
    let body: String
    /// `nil` repeats every day at the same time.
    let day: CalendarDay?
    let minutes: Int

    var dateComponents: DateComponents {
        var components = DateComponents(hour: minutes / 60, minute: minutes % 60)
        if let day {
            let parts = day.components
            components.calendar = Calendar(identifier: .gregorian)
            components.year = parts.year
            components.month = parts.month
            components.day = parts.day
        }
        return components
    }
}

/// Decides which notifications should be waiting. Everything is rebuilt from scratch whenever a log changes.
struct ReminderPlanner {
    /// iOS keeps 64 and silently drops the rest, so the ones furthest away go first.
    static let limit = 60
    /// How many changes of a patch, ring or injection are planned ahead.
    static let birthControlSteps = 8
    /// An injection that is due is mentioned on a few days in a row, not every day until it's done.
    static let injectionSteps = 3
    static let backupInterval = 30

    let settings: ReminderSettings
    let today: CalendarDay
    let minutesNow: Int

    static func plan(
        settings: ReminderSettings,
        forecast: CycleForecast,
        showsFertility: Bool,
        medications: [MedicationItem],
        birthControl: BirthControlPlan? = nil,
        lastInjection: CalendarDay? = nil,
        backupAnchor: CalendarDay? = nil,
        now: Date = Date()
    ) -> [PlannedReminder] {
        let clock = Calendar.current.dateComponents([.hour, .minute], from: now)
        let planner = ReminderPlanner(
            settings: settings,
            today: CalendarDay(now),
            minutesNow: (clock.hour ?? 0) * 60 + (clock.minute ?? 0)
        )
        let daily = planner.daily(medications: medications, birthControl: birthControl)
        let dated = planner.cycle(forecast, showsFertility: showsFertility)
            + planner.steps(of: birthControl, lastInjection: lastInjection)
            + planner.backup(countingFrom: backupAnchor)
        return daily + dated.sorted { ($0.day ?? planner.today) < ($1.day ?? planner.today) }
            .prefix(max(limit - daily.count, 0))
    }

    private func dated(_ kind: String, _ day: CalendarDay, _ body: String, minutes: Int) -> [PlannedReminder] {
        guard day > today || (day == today && minutes > minutesNow) else { return [] }
        return [PlannedReminder(
            id: "\(kind)-\(day.isoString)",
            body: settings.isDiscreet ? L10n.string("notifications.discreet") : body,
            day: day,
            minutes: minutes
        )]
    }

    private func cycle(_ forecast: CycleForecast, showsFertility: Bool) -> [PlannedReminder] {
        var result: [PlannedReminder] = []
        for cycle in forecast.upcoming {
            if settings.beforePeriod {
                result += dated(
                    "period",
                    cycle.periodStart - settings.daysBeforePeriod,
                    L10n.counted("notifications.period", settings.daysBeforePeriod),
                    minutes: settings.minutes
                )
            }
            if settings.beforeFertileWindow, showsFertility {
                result += dated(
                    "fertile",
                    cycle.ovulation.window.lowerBound - 1,
                    L10n.string("notifications.fertile"),
                    minutes: settings.minutes
                )
            }
        }
        if settings.whenLate, let until = forecast.expectedUntil {
            // The day after the likely range, so an ordinary early or late start stays quiet.
            result += dated("late", until + 1, L10n.string("notifications.late"), minutes: settings.minutes)
        }
        return result
    }

    /// Patches, rings, injections and replacements. The pill comes back every day instead.
    private func steps(of plan: BirthControlPlan?, lastInjection: CalendarDay?) -> [PlannedReminder] {
        guard let plan, plan.isReminderOn, plan.method != .pill else { return [] }
        var result: [PlannedReminder] = []
        var day = today
        for _ in 0 ..< (plan.method.hasLaterSteps ? Self.birthControlSteps : Self.injectionSteps) {
            guard let next = plan.nextStep(from: day, lastInjection: lastInjection) else { break }
            result += dated("birth-control", next.day, next.step.title, minutes: plan.minutes)
            day = next.day + 1
        }
        return result
    }

    /// Once every 30 days, planned a few months ahead for people who don't open the app in between.
    private func backup(countingFrom anchor: CalendarDay?) -> [PlannedReminder] {
        guard settings.backup else { return [] }
        let anchor = anchor ?? today
        let first = max((today - anchor) / Self.backupInterval, 1)
        return (first ... first + 2).flatMap { month in
            dated(
                "backup",
                anchor + month * Self.backupInterval,
                L10n.string("notifications.backup"),
                minutes: settings.minutes
            )
        }
    }

    /// The ones that come back every day.
    private func daily(medications: [MedicationItem], birthControl: BirthControlPlan?) -> [PlannedReminder] {
        var result: [PlannedReminder] = []
        if settings.dailyLog {
            result.append(PlannedReminder(
                id: "log",
                body: L10n.string("notifications.log"),
                day: nil,
                minutes: settings.dailyLogMinutes
            ))
        }
        if let birthControl, birthControl.method == .pill, birthControl.isReminderOn {
            // It also comes in the break, because iOS can't leave days out of a daily reminder.
            let hasBreak = birthControl.rhythm < BirthControlPlan.packLength
            result.append(PlannedReminder(
                id: "pill",
                body: L10n.string(settings.isDiscreet
                    ? "notifications.discreet"
                    : hasBreak ? "notifications.pill_with_break" : "notifications.pill"),
                day: nil,
                minutes: birthControl.minutes
            ))
        }
        for medication in medications where medication.isReminderOn {
            result.append(PlannedReminder(
                id: "medication-\(medication.id.uuidString)",
                body: settings.isDiscreet
                    ? L10n.string("notifications.discreet")
                    : L10n.format("notifications.medication", medication.name),
                day: nil,
                minutes: medication.hour * 60 + medication.minute
            ))
        }
        return result
    }
}
