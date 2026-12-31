//
//  LogRepository.swift
//  CycleOne
//

import CoreData
import Foundation
import OSLog

/// Reads and writes everything the user logs. The only place that knows about managed objects.
///
/// Every write is one save. It either all lands or nothing changes, and `false` says it didn't land.
final class LogRepository {
    let context: NSManagedObjectContext

    init(context: NSManagedObjectContext) {
        self.context = context
    }

    // MARK: - Days

    /// Stores an entry, or removes the day when nothing is left in it.
    @discardableResult
    func save(_ entry: DayEntry) -> Bool {
        saveDays([entry])
    }

    @discardableResult
    func saveDays(_ entries: [DayEntry]) -> Bool {
        change { try writeDays(entries) }
    }

    /// Clears a day completely, including the medication ticked off on it.
    @discardableResult
    func deleteDay(_ day: CalendarDay) -> Bool {
        change {
            try writeDays([DayEntry(day: day)])
            try fetch(MedicationDose.self, sortedBy: "takenAt").filter { Int($0.dayNumber) == day.number }
                .forEach(context.delete)
        }
    }

    func writeDays(_ entries: [DayEntry]) throws {
        let existing = try Dictionary(
            grouping: fetch(DayLog.self, sortedBy: "date", with: ["symptoms"]),
            by: \.calendarDay
        )
        let known = try symptomTypes()
        for entry in entries {
            let logs = existing[entry.day] ?? []
            if entry.isEmpty {
                logs.forEach(context.delete)
            } else {
                logs.dropLast().forEach(context.delete)
                write(entry, to: logs.last ?? DayLog(context: context), known: known)
            }
        }
    }

    private func write(_ entry: DayEntry, to log: DayLog, known: [SymptomType]) {
        log.id = log.id ?? UUID()
        log.date = entry.day.midnight()
        log.dayNumber = Int32(clamping: entry.day.number)
        log.flowLevel = entry.flow.rawValue
        log.saidNoFlow = entry.saidNoFlow
        log.painLevel = entry.pain.map { $0 == 0 ? DayLog.noPain : Int16($0) } ?? 0
        log.mood = entry.mood?.rawValue ?? DayLog.notRecorded
        log.energyLevel = entry.energy?.rawValue ?? DayLog.notRecorded
        log.basalTemperature = entry.temperature ?? 0
        log.ignoresTemperature = entry.ignoresTemperature
        log.cervicalFluid = entry.cervicalFluid?.rawValue ?? 0
        log.ovulationTest = entry.ovulationTest?.rawValue ?? 0
        log.pregnancyTest = entry.pregnancyTest?.rawValue ?? 0
        log.intimacy = entry.intimacy?.rawValue ?? 0
        log.birthControlDone = entry.birthControlDone
        log.sleepHours = entry.sleepHours ?? 0
        log.notes = String(entry.notes.prefix(DayEntry.notesLimit))

        let stored = (log.symptoms as? Set<Symptom>) ?? []
        for symptom in stored where !entry.symptoms.contains(symptom.id ?? "") {
            context.delete(symptom)
        }
        for id in entry.symptoms.subtracting(stored.compactMap(\.id)) {
            let type = known.first { $0.id == id }
            let symptom = Symptom(context: context)
            symptom.id = id
            symptom.name = type?.name ?? id
            symptom.category = (type?.category ?? .other).rawValue
            symptom.dayLog = log
        }
    }

    /// CycleOne 1.0 stored only a midnight. Gives those logs a day number once, so later time zone changes
    /// can't move them.
    func numberLegacyDays() {
        change {
            for log in try fetch(DayLog.self, sortedBy: "date") where log.dayNumber == 0 {
                log.dayNumber = Int32(clamping: log.calendarDay.number)
            }
        }
    }

    // MARK: - Cycles

    /// Brings the stored cycles in line with the calculated ones, keeping what the user set on each.
    @discardableResult
    func syncCycles(_ spans: [CycleSpan]) -> Bool {
        change {
            var leftover = try fetch(Cycle.self, sortedBy: "startDate")
            for span in spans {
                // Logging a day before or after can move a start slightly. It's still the same cycle.
                let match = leftover.firstIndex { abs($0.startDay - span.start) <= 3 }
                let cycle = match.map { leftover.remove(at: $0) } ?? Cycle(context: context)
                cycle.id = cycle.id ?? UUID()
                cycle.createdAt = cycle.createdAt ?? Date()
                cycle.set(\.startDate, span.start.midnight())
                cycle.set(\.endDate, span.periodEnd.midnight())
                cycle.set(\.cycleLength, Int16(clamping: span.length ?? 0))
                cycle.set(\.periodLength, Int16(clamping: span.periodLength))
            }
            leftover.forEach(context.delete)
        }
    }

    /// Stores what the user said about a cycle: that it's left out, or that it really was that long.
    @discardableResult
    func set(_ mark: ReferenceWritableKeyPath<Cycle, Bool>, _ isOn: Bool, cycleStarting start: CalendarDay) -> Bool {
        change {
            for cycle in try fetch(Cycle.self, sortedBy: "startDate") where cycle.startDay == start {
                cycle.set(mark, isOn)
            }
        }
    }

    // MARK: - Symptoms

    /// Adds a symptom, or brings back an archived one with the same name. `nil` when it couldn't be saved.
    @discardableResult
    func addSymptom(named name: String, category: SymptomCategory) -> SymptomType? {
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !trimmed.isEmpty else { return nil }

        var id = "custom-" + UUID().uuidString
        let isSaved = change {
            let stored = try fetch(CustomSymptom.self, sortedBy: "createdAt")
            let symptom = stored.first { $0.name?.caseInsensitiveCompare(trimmed) == .orderedSame }
                ?? CustomSymptom(context: context)
            id = symptom.id ?? id
            symptom.id = id
            symptom.createdAt = symptom.createdAt ?? Date()
            symptom.name = trimmed
            symptom.category = category.rawValue
            symptom.isArchived = false
        }
        return isSaved ? SymptomType(id: id, name: trimmed, category: category, isCustom: true) : nil
    }

    /// Takes a symptom out of the picker. Days it was logged on keep it.
    @discardableResult
    func archiveSymptom(id: String) -> Bool {
        change {
            for symptom in try fetch(CustomSymptom.self, sortedBy: "createdAt") where symptom.id == id {
                symptom.isArchived = true
            }
        }
    }

    // MARK: - Medications

    @discardableResult
    func saveMedication(_ item: MedicationItem) -> Bool {
        change { try writeMedication(item) }
    }

    func writeMedication(_ item: MedicationItem) throws {
        let medication = try medication(id: item.id) ?? Medication(context: context)
        medication.id = item.id
        medication.createdAt = medication.createdAt ?? Date()
        medication.name = item.name
        medication.detail = item.detail
        medication.hour = Int16(item.hour)
        medication.minute = Int16(item.minute)
        medication.isReminderOn = item.isReminderOn
        medication.isArchived = item.isArchived
    }

    /// Takes a medication off the list. When it was ticked off before, that stays in the log.
    @discardableResult
    func removeMedication(id: UUID) -> Bool {
        change {
            guard let medication = try medication(id: id) else { return }
            if (medication.doses?.count ?? 0) > 0 {
                medication.isArchived = true
            } else {
                context.delete(medication)
            }
        }
    }

    /// Puts back what was ticked off on a day that had been deleted.
    @discardableResult
    func restoreDoses(_ medicationIDs: Set<UUID>, on day: CalendarDay) -> Bool {
        change {
            for id in medicationIDs {
                try writeDose(true, medication: medication(id: id), on: day)
            }
        }
    }

    @discardableResult
    func setTaken(_ isTaken: Bool, medicationID: UUID, on day: CalendarDay) -> Bool {
        change { try writeDose(isTaken, medication: medication(id: medicationID), on: day) }
    }

    func writeDose(_ isTaken: Bool, medication: Medication?, on day: CalendarDay) {
        guard let medication else { return }
        let taken = (medication.doses as? Set<MedicationDose>) ?? []
        taken.filter { Int($0.dayNumber) == day.number }.forEach(context.delete)
        if isTaken {
            let dose = MedicationDose(context: context)
            dose.dayNumber = Int32(clamping: day.number)
            dose.takenAt = Date()
            dose.medication = medication
        }
    }

    private func medication(id: UUID) throws -> Medication? {
        try fetch(Medication.self, sortedBy: "createdAt").first { $0.id == id }
    }

    // MARK: - Core Data

    func fetch<Object: NSManagedObject>(
        _ type: Object.Type,
        sortedBy key: String,
        with relationships: [String] = []
    ) throws -> [Object] {
        guard hasStore else { throw CocoaError(.persistentStoreOpen) }
        let request = NSFetchRequest<Object>(entityName: String(describing: type))
        request.sortDescriptors = [NSSortDescriptor(key: key, ascending: true)]
        request.relationshipKeyPathsForPrefetching = relationships
        return try context.fetch(request)
    }

    private var hasStore: Bool {
        context.persistentStoreCoordinator?.persistentStores.isEmpty == false
    }

    /// Runs a change and saves it. When anything goes wrong, everything it did is undone.
    @discardableResult
    func change(_ work: () throws -> Void) -> Bool {
        // Saving without an open store raises an exception that Swift can't catch.
        guard hasStore else { return false }
        do {
            try work()
            if context.hasChanges { try context.save() }
            return true
        } catch {
            Logger.storage.error("Saving failed: \(error.localizedDescription)")
            context.rollback()
            return false
        }
    }
}
