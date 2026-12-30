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
enum ReminderPlanner {
    static func plan(
        settings: ReminderSettings,
        forecast: CycleForecast,
        showsFertility: Bool,
        medications: [MedicationItem],
        now: Date = Date()
    ) -> [PlannedReminder] {
        let today = CalendarDay(now)
        let clock = Calendar.current.dateComponents([.hour, .minute], from: now)
        let minutesNow = (clock.hour ?? 0) * 60 + (clock.minute ?? 0)

        func isAhead(_ day: CalendarDay) -> Bool {
            day > today || (day == today && settings.minutes > minutesNow)
        }

        func dated(_ kind: String, _ day: CalendarDay, _ body: String) -> [PlannedReminder] {
            guard isAhead(day) else { return [] }
            return [PlannedReminder(
                id: "\(kind)-\(day.isoString)",
                body: settings.isDiscreet ? L10n.string("notifications.discreet") : body,
                day: day,
                minutes: settings.minutes
            )]
        }

        var result: [PlannedReminder] = []
        for cycle in forecast.upcoming {
            if settings.beforePeriod {
                result += dated(
                    "period",
                    cycle.periodStart - settings.daysBeforePeriod,
                    L10n.counted("notifications.period", settings.daysBeforePeriod)
                )
            }
            if settings.beforeFertileWindow, showsFertility {
                result += dated(
                    "fertile",
                    cycle.fertileWindow.lowerBound - 1,
                    L10n.string("notifications.fertile")
                )
            }
        }

        if settings.whenLate, let next = forecast.next {
            // Two days past the likely range, so an ordinary early or late start stays quiet.
            result += dated("late", next.startRange.upperBound + 2, L10n.string("notifications.late"))
        }

        return result + daily(settings: settings, medications: medications)
    }

    /// The ones that come back every day.
    private static func daily(settings: ReminderSettings, medications: [MedicationItem]) -> [PlannedReminder] {
        var result: [PlannedReminder] = []
        if settings.dailyLog {
            result.append(PlannedReminder(
                id: "log",
                body: L10n.string("notifications.log"),
                day: nil,
                minutes: settings.dailyLogMinutes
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
