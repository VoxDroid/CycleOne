//
//  StoredObjects.swift
//  CycleOne
//

import CoreData
import Foundation

extension DayLog {
    /// Stored for a mood or energy level nobody picked. CycleOne 1.0 saved "neutral" and "normal" instead.
    static let notRecorded: Int16 = -1
    /// Stored when someone said there was no pain. A plain 0 is what CycleOne 1.0 saved for an untouched slider.
    static let noPain: Int16 = -1

    var calendarDay: CalendarDay {
        dayNumber == 0 ? CalendarDay(legacyMidnight: date ?? Date()) : CalendarDay(number: Int(dayNumber))
    }

    var entry: DayEntry {
        var entry = DayEntry(day: calendarDay)
        entry.flow = FlowLevel(rawValue: flowLevel) ?? .none
        entry.saidNoFlow = saidNoFlow
        entry.pain = painLevel == 0 ? nil : max(Int(painLevel), 0)
        entry.mood = Mood(rawValue: mood)
        entry.energy = EnergyLevel(rawValue: energyLevel)
        entry.temperature = basalTemperature > 0 ? basalTemperature : nil
        entry.ignoresTemperature = ignoresTemperature
        entry.cervicalFluid = CervicalFluid(rawValue: cervicalFluid)
        entry.ovulationTest = OvulationTest(rawValue: ovulationTest)
        entry.pregnancyTest = PregnancyTest(rawValue: pregnancyTest)
        entry.intimacy = Intimacy(rawValue: intimacy)
        entry.birthControlDone = birthControlDone
        entry.sleepHours = sleepHours > 0 ? sleepHours : nil
        entry.symptoms = Set(((symptoms as? Set<Symptom>) ?? []).compactMap(\.id))
        entry.notes = notes ?? ""
        return entry
    }
}

extension Cycle {
    var startDay: CalendarDay {
        CalendarDay(legacyMidnight: startDate ?? Date())
    }

    /// Writes only real changes, so an untouched cycle doesn't count as edited.
    func set<Value: Equatable>(_ keyPath: ReferenceWritableKeyPath<Cycle, Value>, _ value: Value) {
        if self[keyPath: keyPath] != value {
            self[keyPath: keyPath] = value
        }
    }
}
