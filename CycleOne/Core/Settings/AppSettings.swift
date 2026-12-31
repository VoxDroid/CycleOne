//
//  AppSettings.swift
//  CycleOne
//

import Combine
import Foundation

/// What the user chose in Settings, backed by `UserDefaults`.
final class AppSettings: ObservableObject {
    enum Key {
        static let predictions = "enablePredictions"
        static let fertility = "showFertility"
        static let cycleLength = "defaultCycleLength"
        static let periodLength = "defaultPeriodLength"
        static let lutealLength = "defaultLutealLength"
        static let sections = "visibleLogSections"
        static let temperatureUnit = "temperatureUnit"
        static let appLock = "appLock"
        static let onboarding = "hasSeenOnboarding"
        // The first three keep the names CycleOne 1.0 used.
        static let periodReminder = "remindBeforePeriod"
        static let fertileReminder = "remindBeforeFertile"
        static let daysBeforePeriod = "daysBeforePeriod"
        static let lateReminder = "remindWhenLate"
        static let logReminder = "remindToLog"
        static let discreetReminders = "discreetReminders"
        static let reminderMinutes = "reminderMinutes"
        static let logReminderMinutes = "logReminderMinutes"
        static let discreetWidget = "discreetWidget"
        static let lastBackup = "lastBackupDay"
        static let backupReminder = "remindToBackUp"
    }

    private let defaults: UserDefaults

    @Published var showsPredictions: Bool { didSet { defaults.set(showsPredictions, forKey: Key.predictions) } }
    @Published var showsFertility: Bool { didSet { defaults.set(showsFertility, forKey: Key.fertility) } }
    @Published var cycleDefaults: CycleDefaults {
        didSet {
            defaults.set(cycleDefaults.cycleLength, forKey: Key.cycleLength)
            defaults.set(cycleDefaults.periodLength, forKey: Key.periodLength)
            defaults.set(cycleDefaults.lutealLength, forKey: Key.lutealLength)
        }
    }

    @Published var visibleSections: Set<LogSection> {
        didSet { defaults.set(visibleSections.map(\.rawValue).sorted(), forKey: Key.sections) }
    }

    @Published var temperatureUnit: TemperatureUnit {
        didSet { defaults.set(temperatureUnit.rawValue, forKey: Key.temperatureUnit) }
    }

    @Published var usesAppLock: Bool { didSet { defaults.set(usesAppLock, forKey: Key.appLock) } }
    @Published var hasSeenOnboarding: Bool { didSet { defaults.set(hasSeenOnboarding, forKey: Key.onboarding) } }
    @Published var reminders: ReminderSettings {
        didSet {
            defaults.set(reminders.beforePeriod, forKey: Key.periodReminder)
            defaults.set(reminders.beforeFertileWindow, forKey: Key.fertileReminder)
            defaults.set(reminders.daysBeforePeriod, forKey: Key.daysBeforePeriod)
            defaults.set(reminders.whenLate, forKey: Key.lateReminder)
            defaults.set(reminders.dailyLog, forKey: Key.logReminder)
            defaults.set(reminders.backup, forKey: Key.backupReminder)
            defaults.set(reminders.isDiscreet, forKey: Key.discreetReminders)
            defaults.set(reminders.minutes, forKey: Key.reminderMinutes)
            defaults.set(reminders.dailyLogMinutes, forKey: Key.logReminderMinutes)
        }
    }

    @Published var hidesWidgetDetails: Bool {
        didSet { defaults.set(hidesWidgetDetails, forKey: Key.discreetWidget) }
    }

    /// The day the last backup was made.
    @Published var lastBackup: CalendarDay? {
        didSet { defaults.set(lastBackup?.isoString, forKey: Key.lastBackup) }
    }

    init(defaults: UserDefaults = .app) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.predictions: true,
            Key.fertility: true,
            Key.cycleLength: 28,
            Key.periodLength: 5,
            Key.lutealLength: 14,
            Key.sections: LogSection.shownByDefault.map(\.rawValue),
            Key.daysBeforePeriod: 1,
            Key.discreetReminders: true,
            Key.reminderMinutes: 8 * 60,
            Key.logReminderMinutes: 20 * 60,
        ])

        showsPredictions = defaults.bool(forKey: Key.predictions)
        showsFertility = defaults.bool(forKey: Key.fertility)
        cycleDefaults = CycleDefaults(
            cycleLength: defaults.integer(forKey: Key.cycleLength),
            periodLength: defaults.integer(forKey: Key.periodLength),
            lutealLength: defaults.integer(forKey: Key.lutealLength)
        )
        visibleSections = Set((defaults.stringArray(forKey: Key.sections) ?? []).compactMap(LogSection.init))
            .union([.flow])
        temperatureUnit = defaults.string(forKey: Key.temperatureUnit).flatMap(TemperatureUnit.init)
            ?? Self.localTemperatureUnit(for: .current)
        usesAppLock = defaults.bool(forKey: Key.appLock)
        hasSeenOnboarding = defaults.bool(forKey: Key.onboarding)
        reminders = ReminderSettings(
            beforePeriod: defaults.bool(forKey: Key.periodReminder),
            daysBeforePeriod: defaults.integer(forKey: Key.daysBeforePeriod),
            beforeFertileWindow: defaults.bool(forKey: Key.fertileReminder),
            whenLate: defaults.bool(forKey: Key.lateReminder),
            dailyLog: defaults.bool(forKey: Key.logReminder),
            backup: defaults.bool(forKey: Key.backupReminder),
            isDiscreet: defaults.bool(forKey: Key.discreetReminders),
            minutes: defaults.integer(forKey: Key.reminderMinutes),
            dailyLogMinutes: defaults.integer(forKey: Key.logReminderMinutes)
        )
        hidesWidgetDetails = defaults.bool(forKey: Key.discreetWidget)
        lastBackup = defaults.string(forKey: Key.lastBackup).flatMap(CalendarDay.init(isoString:))
    }

    /// The settings that go into a backup. The lock and the look belong to a phone, so they stay out.
    var snapshot: SettingsSnapshot {
        SettingsSnapshot(
            showsPredictions: showsPredictions,
            showsFertility: showsFertility,
            cycleLength: cycleDefaults.cycleLength,
            periodLength: cycleDefaults.periodLength,
            lutealLength: cycleDefaults.lutealLength,
            sections: visibleSections.map(\.rawValue).sorted(),
            temperatureUnit: temperatureUnit.rawValue
        )
    }

    func apply(_ snapshot: SettingsSnapshot) {
        showsPredictions = snapshot.showsPredictions
        showsFertility = snapshot.showsFertility
        cycleDefaults = CycleDefaults(
            cycleLength: snapshot.cycleLength.limited(to: CycleDefaults.cycleLengthRange),
            periodLength: snapshot.periodLength.limited(to: CycleDefaults.periodLengthRange),
            lutealLength: snapshot.lutealLength.limited(to: CycleDefaults.lutealLengthRange)
        )
        visibleSections = Set(snapshot.sections.compactMap(LogSection.init)).union([.flow])
        temperatureUnit = TemperatureUnit(rawValue: snapshot.temperatureUnit) ?? temperatureUnit
    }

    static func localTemperatureUnit(for locale: Locale) -> TemperatureUnit {
        locale.measurementSystem == .us ? .fahrenheit : .celsius
    }
}

struct SettingsSnapshot: Codable, Equatable {
    var showsPredictions: Bool
    var showsFertility: Bool
    var cycleLength: Int
    var periodLength: Int
    var lutealLength: Int
    var sections: [String]
    var temperatureUnit: String
}

extension Comparable {
    func limited(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

struct ReminderSettings: Equatable {
    var beforePeriod = false
    var daysBeforePeriod = 1
    var beforeFertileWindow = false
    var whenLate = false
    var dailyLog = false
    /// Once every 30 days, and only while there's no newer backup.
    var backup = false
    /// Keeps the words "period" and "fertile" off the lock screen.
    var isDiscreet = true
    /// Minutes after midnight.
    var minutes = 8 * 60
    var dailyLogMinutes = 20 * 60

    static let dayChoices = [1, 2, 3, 5]
}
