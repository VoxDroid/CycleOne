//
//  LogRepository+Everything.swift
//  CycleOne
//

import CoreData
import Foundation

extension LogRepository {
    // MARK: - Situation and birth control

    /// Replaces the whole list, because one change can end or remove another.
    @discardableResult
    func saveStages(_ stages: [LifeStageItem]) -> Bool {
        change { try writeStages(stages) }
    }

    private func writeStages(_ stages: [LifeStageItem]) throws {
        try fetch(LifeStage.self, sortedBy: "startDay").forEach(context.delete)
        for stage in stages {
            let stored = LifeStage(context: context)
            stored.id = stage.id
            stored.kind = stage.situation.rawValue
            stored.startDay = Int32(clamping: stage.start.number)
            stored.isUndated = !stage.isDateKnown
        }
    }

    @discardableResult
    func saveBirthControl(_ plans: [BirthControlPlan]) -> Bool {
        change { try writeBirthControl(plans) }
    }

    private func writeBirthControl(_ plans: [BirthControlPlan]) throws {
        try fetch(Contraception.self, sortedBy: "startDay").forEach(context.delete)
        for plan in plans {
            let stored = Contraception(context: context)
            stored.id = plan.id
            stored.method = plan.method.rawValue
            stored.startDay = Int32(clamping: plan.start.number)
            stored.endDay = Int32(clamping: plan.end?.number ?? 0)
            stored.replaceDay = Int32(clamping: plan.replaceOn?.number ?? 0)
            stored.rhythm = Int16(clamping: plan.rhythm)
            stored.minutes = Int16(clamping: plan.minutes)
            stored.isReminderOn = plan.isReminderOn
        }
    }

    // MARK: - Everything

    /// Puts a backup into the log in one save. The entries are already joined with what was there.
    /// - Parameter keepsMine: Medications, the situation and the method on this phone stay as they are.
    @discardableResult
    func restore(_ backup: Backup, entries: [DayEntry], keepsMine: Bool = false) -> Bool {
        change {
            let stored = try fetch(CustomSymptom.self, sortedBy: "createdAt").compactMap(\.id)
            for type in backup.customSymptoms where !stored.contains(type.id) {
                let symptom = CustomSymptom(context: context)
                symptom.id = type.id
                symptom.createdAt = Date()
                symptom.name = type.name
                symptom.category = type.category.rawValue
                symptom.isArchived = type.isArchived
            }
            try writeDays(entries)
            let known = try Set(fetch(Medication.self, sortedBy: "createdAt").compactMap(\.id))
            try backup.medications.filter { !keepsMine || !known.contains($0.id) }.forEach(writeMedication)
            let medications = try fetch(Medication.self, sortedBy: "createdAt")
            for dose in backup.doses {
                writeDose(true, medication: medications.first { $0.id == dose.medication }, on: dose.day)
            }
            let hasStages = try !fetch(LifeStage.self, sortedBy: "startDay").isEmpty
            if !backup.stages.isEmpty, !keepsMine || !hasStages { try writeStages(backup.stages) }
            let hasMethod = try !fetch(Contraception.self, sortedBy: "startDay").isEmpty
            if !backup.birthControl.isEmpty, !keepsMine || !hasMethod { try writeBirthControl(backup.birthControl) }
        }
    }

    @discardableResult
    func deleteEverything() -> Bool {
        change {
            try fetch(DayLog.self, sortedBy: "date").forEach(context.delete)
            try fetch(Cycle.self, sortedBy: "startDate").forEach(context.delete)
            try fetch(CustomSymptom.self, sortedBy: "createdAt").forEach(context.delete)
            try fetch(Medication.self, sortedBy: "createdAt").forEach(context.delete)
            try fetch(LifeStage.self, sortedBy: "startDay").forEach(context.delete)
            try fetch(Contraception.self, sortedBy: "startDay").forEach(context.delete)
        }
    }
}
