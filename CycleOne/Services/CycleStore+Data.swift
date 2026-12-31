//
//  CycleStore+Data.swift
//  CycleOne
//

import Foundation

/// Everything that isn't a day: marks on cycles, symptoms, medication, the situation, birth control, and the
/// whole log at once.
extension CycleStore {
    // MARK: - Is the period still going?

    /// "Still going": fills the days since the last bleeding, today included. Days with an answer keep it.
    func continuePeriod() {
        guard let cycle = currentCycle else { return }
        let days = (1 ... max(today - cycle.periodEnd, 1)).map { cycle.periodEnd + $0 }
            .filter { entry(on: $0).answeredFlow == nil }
        setPeriodDays(Set(days), in: days)
    }

    /// "It's over": the last bleeding day logged was the last one.
    func endPeriod() {
        change(today) { $0.answeredFlow = FlowLevel.none }
    }

    // MARK: - Cycles and symptoms

    func setExcluded(_ isExcluded: Bool, cycle: CycleSpan) {
        persist { $0.set(\.isExcluded, isExcluded, cycleStarting: cycle.start) }
    }

    /// "It really was that long": from now on the cycle counts, and nobody asks about a missing period.
    func confirmLength(of cycle: CycleSpan) {
        persist { $0.set(\.isConfirmed, true, cycleStarting: cycle.start) }
    }

    /// `nil` for an empty name, and when it couldn't be saved, which is then in `trouble`.
    @discardableResult
    func addSymptom(named name: String, category: SymptomCategory) -> SymptomType? {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        var symptom: SymptomType?
        persist {
            symptom = $0.addSymptom(named: name, category: category)
            return symptom != nil
        }
        return symptom
    }

    func removeSymptom(id: String) {
        persist { $0.archiveSymptom(id: id) }
    }

    // MARK: - Medication

    @discardableResult
    func saveMedication(_ medication: MedicationItem) -> Bool {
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
    /// For a pregnancy that is already going on, it corrects the date.
    func setSituation(_ situation: LifeSituation, from start: CalendarDay, isDateKnown: Bool = true) {
        var earlier = stages.filter { $0.start < start }
        if situation == .pregnant, earlier.last?.situation == .pregnant { earlier.removeLast() }
        let isSame = (earlier.last?.situation ?? .tracking) == situation
        let new = LifeStageItem(situation: situation, start: start, isDateKnown: isDateKnown)
        let all = isSame ? earlier : earlier + [new]
        persist { $0.saveStages(all) }
    }

    /// As if the situation had never been picked.
    func removeSituation() {
        let others = stages.filter { $0 != currentStage }
        persist { $0.saveStages(others) }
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
        let isAllowed = await notifications.requestPermission()
        // What was planned before there was an answer may not have been accepted.
        recalculate()
        return isAllowed
    }

    /// Whether anything is waiting to be sent, so that it makes sense to ask for permission.
    var hasReminders: Bool {
        let reminders = settings.reminders
        return reminders.beforePeriod || reminders.beforeFertileWindow || reminders.whenLate || reminders.dailyLog
            || reminders.backup || medications.contains(where: \.isReminderOn)
            || birthControl.map { $0.isReminderOn && $0.method.hasRoutine } == true
    }

    /// `false` only when the user has said no. Before they were asked, reminders may still work.
    func mayNotify() async -> Bool {
        await notifications.mayNotify()
    }

    // MARK: - Everything

    func deleteEverything() {
        guard persist({ $0.deleteEverything() }, orTry: { [weak self] in self?.deleteEverything() }) else { return }
        forgetUndo()
        PersistenceController.removeKept(PersistenceController.keptFolders())
        TemporaryFiles.clear()
    }

    /// Days that a backup and this phone both have, with something else in them.
    func differingDays(in backup: Backup) -> Int {
        backup.entries.filter { theirs in entries[theirs.day].map { $0 != theirs } ?? false }.count
    }

    /// Whether a backup would put another situation or another method in the place of the ones here.
    func replacesSituation(with backup: Backup) -> Bool {
        func same<Value: Equatable>(_ mine: [Value], _ theirs: [Value]) -> Bool {
            mine.isEmpty || theirs.isEmpty || mine == theirs
        }
        return !same(stages.map(\.situation), backup.stages.map(\.situation))
            || !same(birthControlHistory.map(\.method), backup.birthControl.map(\.method))
    }

    /// Adds a backup to what is here.
    /// - Parameter keepsMine: What happens to a day that's in both, and to everything there can only be one of.
    ///   `true` leaves what is on this phone alone.
    func restore(_ backup: Backup, keepsMine: Bool = false) -> Bool {
        let days = backup.entries.filter { !keepsMine || entries[$0.day] == nil }
        guard persist({ $0.restore(backup, entries: days, keepsMine: keepsMine) }) else { return false }
        for cycle in cycles where backup.excludedStarts.contains(cycle.start) && !cycle.isExcluded {
            setExcluded(true, cycle: cycle)
        }
        for cycle in cycles where backup.confirmedStarts.contains(cycle.start) && !cycle.isConfirmed {
            confirmLength(of: cycle)
        }
        forgetUndo()
        if !keepsMine, let kept = backup.settings { settings.apply(kept) }
        return true
    }

    /// Adds what another app exported. Where a day is already logged here, what's here stays and only the
    /// gaps are filled.
    func add(_ imported: ImportedLog) -> Bool {
        write(imported.entries.values.map { entry(on: $0.day).filled(from: $0) })
    }

    func makeBackup() -> Backup {
        Backup(
            entries: entries.values.sorted { $0.day < $1.day },
            customSymptoms: knownTypes.values.filter(\.isCustom).sorted { $0.name < $1.name },
            medications: allMedications,
            doses: doses.flatMap { day, ids in ids.map { Backup.Dose(medication: $0, day: day) } }
                .sorted { ($0.day, $0.medication.uuidString) < ($1.day, $1.medication.uuidString) },
            excludedStarts: cycles.filter(\.isExcluded).map(\.start),
            confirmedStarts: cycles.filter(\.isConfirmed).map(\.start),
            stages: stages,
            birthControl: birthControlHistory,
            settings: settings.snapshot
        )
    }
}
