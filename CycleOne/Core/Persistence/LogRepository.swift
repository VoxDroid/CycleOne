//
//  LogRepository.swift
//  CycleOne
//

import CoreData
import Foundation
import OSLog

struct MedicationItem: Equatable, Identifiable {
    let id: UUID
    var name: String
    var detail = ""
    var hour = 8
    var minute = 0
    var isReminderOn = true
}

/// Reads and writes logs, custom symptoms and medications. The only place that knows about managed objects.
final class LogRepository {
    let context: NSManagedObjectContext
    /// Called when a save fails, so the user hears about it instead of losing an entry in silence.
    var onFailure: (() -> Void)?

    init(context: NSManagedObjectContext) {
        self.context = context
    }

    // MARK: - Days

    func entries() -> [CalendarDay: DayEntry] {
        let logs = fetch(DayLog.self, sortedBy: "date")
        return Dictionary(logs.map { ($0.calendarDay, $0.entry) }, uniquingKeysWith: { _, latest in latest })
    }

    /// Stores an entry, or removes the day when nothing is left in it.
    func save(_ entry: DayEntry) {
        saveDays([entry])
    }

    func saveDays(_ entries: [DayEntry]) {
        let existing = Dictionary(grouping: fetch(DayLog.self, sortedBy: "date"), by: \.calendarDay)
        for entry in entries {
            let logs = existing[entry.day] ?? []
            if entry.isEmpty {
                logs.forEach(context.delete)
            } else {
                logs.dropLast().forEach(context.delete)
                write(entry, to: logs.last ?? DayLog(context: context))
            }
        }
        commit()
    }

    private func write(_ entry: DayEntry, to log: DayLog) {
        log.id = log.id ?? UUID()
        log.date = entry.day.midnight()
        log.dayNumber = Int32(entry.day.number)
        log.flowLevel = entry.flow.rawValue
        log.painLevel = Int16(entry.pain)
        log.mood = entry.mood?.rawValue ?? DayLog.notRecorded
        log.energyLevel = entry.energy?.rawValue ?? DayLog.notRecorded
        log.basalTemperature = entry.temperature ?? 0
        log.cervicalFluid = entry.cervicalFluid?.rawValue ?? 0
        log.ovulationTest = entry.ovulationTest?.rawValue ?? 0
        log.intimacy = entry.intimacy?.rawValue ?? 0
        log.sleepHours = entry.sleepHours ?? 0
        log.notes = String(entry.notes.prefix(DayEntry.notesLimit))

        let stored = (log.symptoms as? Set<Symptom>) ?? []
        for symptom in stored where !entry.symptoms.contains(symptom.id ?? "") {
            context.delete(symptom)
        }
        let known = symptomTypes(includingArchived: true)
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
        for log in fetch(DayLog.self, sortedBy: "date") where log.dayNumber == 0 {
            log.dayNumber = Int32(log.calendarDay.number)
        }
        commit()
    }

    // MARK: - Cycles

    /// Brings the stored cycles in line with the calculated ones, keeping what the user set on each.
    func syncCycles(_ spans: [CycleSpan]) {
        var leftover = fetch(Cycle.self, sortedBy: "startDate")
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
        commit()
    }

    func excludedStarts() -> [CalendarDay] {
        fetch(Cycle.self, sortedBy: "startDate").filter(\.isExcluded).map(\.startDay)
    }

    func setExcluded(_ isExcluded: Bool, cycleStarting start: CalendarDay) {
        for cycle in fetch(Cycle.self, sortedBy: "startDate") where cycle.startDay == start {
            cycle.isExcluded = isExcluded
        }
        commit()
    }

    // MARK: - Symptoms

    func symptomTypes(includingArchived: Bool = false) -> [SymptomType] {
        let custom = fetch(CustomSymptom.self, sortedBy: "createdAt")
            .filter { includingArchived || !$0.isArchived }
            .map {
                SymptomType(
                    id: $0.id ?? "",
                    name: $0.name ?? "",
                    category: .stored($0.category),
                    isCustom: true
                )
            }
        return SymptomType.builtIn + custom
    }

    /// Adds a symptom, or brings back an archived one with the same name.
    @discardableResult
    func addSymptom(named name: String, category: SymptomCategory) -> SymptomType? {
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !trimmed.isEmpty else { return nil }

        let stored = fetch(CustomSymptom.self, sortedBy: "createdAt")
        let symptom = stored.first { $0.name?.caseInsensitiveCompare(trimmed) == .orderedSame }
            ?? CustomSymptom(context: context)
        symptom.id = symptom.id ?? "custom-" + UUID().uuidString
        symptom.createdAt = symptom.createdAt ?? Date()
        symptom.name = trimmed
        symptom.category = category.rawValue
        symptom.isArchived = false
        commit()
        return symptomTypes().first { $0.name == trimmed && $0.isCustom }
    }

    /// Puts a symptom from a backup back under its old id, so restored days still find it.
    func restore(_ type: SymptomType) {
        let stored = fetch(CustomSymptom.self, sortedBy: "createdAt")
        guard !stored.contains(where: { $0.id == type.id }) else { return }
        let symptom = CustomSymptom(context: context)
        symptom.id = type.id
        symptom.createdAt = Date()
        symptom.name = type.name
        symptom.category = type.category.rawValue
        commit()
    }

    /// Takes a symptom out of the picker. Days it was logged on keep it.
    func archiveSymptom(id: String) {
        for symptom in fetch(CustomSymptom.self, sortedBy: "createdAt") where symptom.id == id {
            symptom.isArchived = true
        }
        commit()
    }

    // MARK: - Medications

    func medications() -> [MedicationItem] {
        fetch(Medication.self, sortedBy: "createdAt").map {
            MedicationItem(
                id: $0.id ?? UUID(),
                name: $0.name ?? "",
                detail: $0.detail ?? "",
                hour: Int($0.hour),
                minute: Int($0.minute),
                isReminderOn: $0.isReminderOn
            )
        }
    }

    func saveMedication(_ item: MedicationItem) {
        let medication = medication(id: item.id) ?? Medication(context: context)
        medication.id = item.id
        medication.createdAt = medication.createdAt ?? Date()
        medication.name = item.name
        medication.detail = item.detail
        medication.hour = Int16(item.hour)
        medication.minute = Int16(item.minute)
        medication.isReminderOn = item.isReminderOn
        commit()
    }

    func deleteMedication(id: UUID) {
        medication(id: id).map(context.delete)
        commit()
    }

    func doses() -> [CalendarDay: Set<UUID>] {
        fetch(MedicationDose.self, sortedBy: "takenAt").reduce(into: [:]) { result, dose in
            if let id = dose.medication?.id {
                result[CalendarDay(number: Int(dose.dayNumber)), default: []].insert(id)
            }
        }
    }

    func setTaken(_ isTaken: Bool, medicationID: UUID, on day: CalendarDay) {
        guard let medication = medication(id: medicationID) else { return }
        let taken = (medication.doses as? Set<MedicationDose>) ?? []
        taken.filter { Int($0.dayNumber) == day.number }.forEach(context.delete)
        if isTaken {
            let dose = MedicationDose(context: context)
            dose.dayNumber = Int32(day.number)
            dose.takenAt = Date()
            dose.medication = medication
        }
        commit()
    }

    private func medication(id: UUID) -> Medication? {
        fetch(Medication.self, sortedBy: "createdAt").first { $0.id == id }
    }

    // MARK: - Everything

    func deleteEverything() {
        fetch(DayLog.self, sortedBy: "date").forEach(context.delete)
        fetch(Cycle.self, sortedBy: "startDate").forEach(context.delete)
        fetch(CustomSymptom.self, sortedBy: "createdAt").forEach(context.delete)
        fetch(Medication.self, sortedBy: "createdAt").forEach(context.delete)
        commit()
    }

    // MARK: - Core Data

    private func fetch<Object: NSManagedObject>(_ type: Object.Type, sortedBy key: String) -> [Object] {
        let request = NSFetchRequest<Object>(entityName: String(describing: type))
        request.sortDescriptors = [NSSortDescriptor(key: key, ascending: true)]
        do {
            return try context.fetch(request)
        } catch {
            Logger.storage.error("Fetching \(String(describing: type)) failed: \(error.localizedDescription)")
            return []
        }
    }

    private func commit() {
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            Logger.storage.error("Saving failed: \(error.localizedDescription)")
            context.rollback()
            onFailure?()
        }
    }
}

extension DayLog {
    /// Stored for a mood or energy level nobody picked. CycleOne 1.0 saved "neutral" and "normal" instead.
    static let notRecorded: Int16 = -1

    var calendarDay: CalendarDay {
        dayNumber == 0 ? CalendarDay(legacyMidnight: date ?? Date()) : CalendarDay(number: Int(dayNumber))
    }

    var entry: DayEntry {
        var entry = DayEntry(day: calendarDay)
        entry.flow = FlowLevel(rawValue: flowLevel) ?? .none
        entry.pain = Int(painLevel)
        entry.mood = Mood(rawValue: mood)
        entry.energy = EnergyLevel(rawValue: energyLevel)
        entry.temperature = basalTemperature > 0 ? basalTemperature : nil
        entry.cervicalFluid = CervicalFluid(rawValue: cervicalFluid)
        entry.ovulationTest = OvulationTest(rawValue: ovulationTest)
        entry.intimacy = Intimacy(rawValue: intimacy)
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
