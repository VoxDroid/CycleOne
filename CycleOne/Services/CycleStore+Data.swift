//
//  CycleStore+Data.swift
//  CycleOne
//

import Foundation

/// Medication, situation, birth control, and the whole log at once.
extension CycleStore {
    func saveMedication(_ medication: MedicationItem) {
        persist { $0.saveMedication(medication) }
    }

    func removeMedication(id: UUID) {
        persist { $0.removeMedication(id: id) }
    }

    func toggleTaken(_ medication: MedicationItem, on day: CalendarDay) {
        let isTaken = doses[day]?.contains(medication.id) ?? false
        persist { $0.setTaken(!isTaken, medicationID: medication.id, on: day) }
    }

    /// Starts a new situation. Changes that were planned for later than its first day make no sense any more.
    func setSituation(_ situation: LifeSituation, from start: CalendarDay) {
        let earlier = stages.filter { $0.start < start }
        let isSame = (earlier.last?.situation ?? .tracking) == situation && situation != .pregnant
        let new = isSame ? earlier : earlier + [LifeStageItem(situation: situation, start: start)]
        persist { $0.saveStages(new) }
    }

    /// Starts using a method, or changes the one in use.
    func saveBirthControl(_ plan: BirthControlPlan) {
        var plans = birthControlHistory.filter { $0.id != plan.id }
        for index in plans.indices where plans[index].end == nil {
            plans[index].end = max(plan.start - 1, plans[index].start)
        }
        let all = (plans + [plan]).sorted { $0.start < $1.start }
        persist { $0.saveBirthControl(all) }
    }

    func stopBirthControl() {
        let plans = birthControlHistory.map { plan in
            var ended = plan
            ended.end = plan.end ?? max(today, plan.start)
            return ended
        }
        persist { $0.saveBirthControl(plans) }
    }

    // MARK: - Reminders

    func requestNotificationPermission() async -> Bool {
        await notifications.requestPermission()
    }

    /// `false` only when the user has said no. Before they were asked, reminders may still work.
    func mayNotify() async -> Bool {
        await notifications.mayNotify()
    }

    // MARK: - Everything

    func deleteEverything() {
        guard persist({ $0.deleteEverything() }) else { return }
        forgetUndo()
        PersistenceController.removeKept(PersistenceController.keptFolders())
        TemporaryFiles.clear()
    }

    /// Days that a backup and this phone both have, with something else in them.
    func differingDays(in backup: Backup) -> Int {
        backup.entries.filter { theirs in entries[theirs.day].map { $0 != theirs } ?? false }.count
    }

    /// Adds a backup to what is here.
    /// - Parameter keepsMine: What happens to a day that's in both. `true` leaves the one on this phone alone.
    func restore(_ backup: Backup, keepsMine: Bool = false) -> Bool {
        let days = backup.entries.filter { !keepsMine || entries[$0.day] == nil }
        guard persist({ $0.restore(backup, entries: days) }) else { return false }
        for cycle in cycles where backup.excludedStarts.contains(cycle.start) && !cycle.isExcluded {
            setExcluded(true, cycle: cycle)
        }
        forgetUndo()
        if let kept = backup.settings { settings.apply(kept) }
        return true
    }

    /// Adds what another app exported. Where a day is already logged here, what's here stays and only the
    /// gaps are filled.
    func add(_ imported: ImportedLog) -> Bool {
        write(imported.entries.values.map { theirs in
            guard let mine = entries[theirs.day] else { return theirs }
            var joined = theirs.merged(with: mine)
            joined.answeredFlow = mine.answeredFlow ?? theirs.answeredFlow
            joined.pain = mine.pain ?? theirs.pain
            return joined
        })
    }

    func makeBackup() -> Backup {
        Backup(
            entries: entries.values.sorted { $0.day < $1.day },
            customSymptoms: knownTypes.values.filter(\.isCustom).sorted { $0.name < $1.name },
            medications: allMedications,
            doses: doses.flatMap { day, ids in ids.map { Backup.Dose(medication: $0, day: day) } }
                .sorted { ($0.day, $0.medication.uuidString) < ($1.day, $1.medication.uuidString) },
            excludedStarts: cycles.filter(\.isExcluded).map(\.start),
            stages: stages,
            birthControl: birthControlHistory,
            settings: settings.snapshot
        )
    }
}
