//
//  StoredLog.swift
//  CycleOne
//

import CoreData
import Foundation

struct MedicationItem: Equatable, Identifiable {
    let id: UUID
    var name: String
    var detail = ""
    var hour = 8
    var minute = 0
    var isReminderOn = true
    /// Removed from the list, but kept because it was ticked off on some days.
    var isArchived = false
}

/// Everything in storage, read in one go.
struct StoredLog: Equatable {
    var entries: [CalendarDay: DayEntry] = [:]
    /// Built-in symptoms and the user's own, archived ones included.
    var symptomTypes: [SymptomType] = SymptomType.builtIn
    var medications: [MedicationItem] = []
    var doses: [CalendarDay: Set<UUID>] = [:]
    /// Oldest first.
    var stages: [LifeStageItem] = []
    /// Oldest first.
    var birthControl: [BirthControlPlan] = []
}

extension LogRepository {
    // MARK: - Reading

    /// Throws when the storage can't be read, so an unreadable log is never mistaken for an empty one.
    func load() throws -> StoredLog {
        try StoredLog(
            entries: entries(),
            symptomTypes: symptomTypes(),
            medications: medications(),
            doses: doses(),
            stages: stages(),
            birthControl: birthControl()
        )
    }

    func entries() throws -> [CalendarDay: DayEntry] {
        let logs = try fetch(DayLog.self, sortedBy: "date", with: ["symptoms"])
        return Dictionary(logs.map { ($0.calendarDay, $0.entry) }, uniquingKeysWith: { $0.merged(with: $1) })
    }

    func symptomTypes() throws -> [SymptomType] {
        try SymptomType.builtIn + fetch(CustomSymptom.self, sortedBy: "createdAt").map {
            SymptomType(
                id: $0.id ?? "",
                name: $0.name ?? "",
                category: .stored($0.category),
                isCustom: true,
                isArchived: $0.isArchived
            )
        }
    }

    func medications() throws -> [MedicationItem] {
        try fetch(Medication.self, sortedBy: "createdAt").map {
            MedicationItem(
                id: $0.id ?? UUID(),
                name: $0.name ?? "",
                detail: $0.detail ?? "",
                hour: Int($0.hour),
                minute: Int($0.minute),
                isReminderOn: $0.isReminderOn,
                isArchived: $0.isArchived
            )
        }
    }

    func doses() throws -> [CalendarDay: Set<UUID>] {
        try fetch(MedicationDose.self, sortedBy: "takenAt", with: ["medication"]).reduce(into: [:]) { result, dose in
            if let id = dose.medication?.id {
                result[CalendarDay(number: Int(dose.dayNumber)), default: []].insert(id)
            }
        }
    }

    func stages() throws -> [LifeStageItem] {
        try fetch(LifeStage.self, sortedBy: "startDay").map {
            LifeStageItem(
                id: $0.id ?? UUID(),
                situation: $0.kind.flatMap(LifeSituation.init) ?? .tracking,
                start: CalendarDay(number: Int($0.startDay)),
                isDateKnown: !$0.isUndated
            )
        }
    }

    func birthControl() throws -> [BirthControlPlan] {
        try fetch(Contraception.self, sortedBy: "startDay").compactMap { stored in
            guard let method = stored.method.flatMap(BirthControlMethod.init) else { return nil }
            var plan = BirthControlPlan(method: method, start: CalendarDay(number: Int(stored.startDay)))
            plan.id = stored.id ?? plan.id
            plan.end = stored.endDay == 0 ? nil : CalendarDay(number: Int(stored.endDay))
            plan.replaceOn = stored.replaceDay == 0 ? nil : CalendarDay(number: Int(stored.replaceDay))
            plan.rhythm = Int(stored.rhythm)
            plan.minutes = Int(stored.minutes)
            plan.isReminderOn = stored.isReminderOn
            return plan
        }
    }

    /// First days of the cycles with a mark on them.
    func starts(marked mark: KeyPath<Cycle, Bool>) throws -> Set<CalendarDay> {
        try Set(fetch(Cycle.self, sortedBy: "startDate").filter { $0[keyPath: mark] }.map(\.startDay))
    }
}
