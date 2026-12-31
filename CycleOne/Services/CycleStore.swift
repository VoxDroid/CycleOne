//
//  CycleStore.swift
//  CycleOne
//

import Combine
import CoreData
import Foundation
import UIKit

/// The app's single source of truth: logged days, the cycles they form, and the estimates made from them.
final class CycleStore: ObservableObject {
    /// Something the user has to hear about.
    struct Trouble: Equatable {
        let id = UUID()
        let messageKey: String
        /// Does what failed once more. It holds on to what was typed, so trying again loses nothing.
        let retry: () -> Void

        static func == (lhs: Trouble, rhs: Trouble) -> Bool {
            lhs.id == rhs.id
        }
    }

    @Published private(set) var entries: [CalendarDay: DayEntry] = [:]
    @Published private(set) var cycles: [CycleSpan] = []
    @Published private(set) var statistics = CycleStatistics()
    @Published private(set) var forecast = CycleForecast()
    /// What the pickers offer.
    @Published private(set) var symptomTypes: [SymptomType] = SymptomType.builtIn
    /// The ones in use. Removed ones stay in the backup and on the days they were ticked off.
    @Published private(set) var medications: [MedicationItem] = []
    @Published private(set) var doses: [CalendarDay: Set<UUID>] = [:]
    @Published private(set) var stages: [LifeStageItem] = []
    @Published private(set) var birthControlHistory: [BirthControlPlan] = []
    @Published private(set) var today: CalendarDay
    @Published var trouble: Trouble?
    /// The change that can still be taken back.
    @Published private(set) var undo: UndoStep?

    let settings: AppSettings
    private let repository: LogRepository
    let notifications: NotificationService
    private let snapshots: WidgetSnapshotStore
    private(set) var knownTypes: [String: SymptomType] = [:]
    private(set) var allMedications: [MedicationItem] = []
    /// Fertile days of cycles that have ended, by the day the cycle started.
    private(set) var pastOvulations: [CalendarDay: OvulationEstimate] = [:]
    private var excludedStarts: Set<CalendarDay> = []
    private var syncedCycles: [CycleSpan]?
    private var subscriptions = Set<AnyCancellable>()
    private(set) var reminderTask: Task<Void, Never>?

    init(
        context: NSManagedObjectContext,
        settings: AppSettings,
        notifications: NotificationService = NotificationService(),
        snapshots: WidgetSnapshotStore = .shared,
        today: CalendarDay = .today
    ) {
        self.settings = settings
        self.notifications = notifications
        self.snapshots = snapshots
        self.today = today
        repository = LogRepository(context: context)
        repository.numberLegacyDays()
        reload()

        // Settings change what is estimated, shown on widgets and scheduled.
        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.recalculate() }
            .store(in: &subscriptions)
        // Sent at midnight and when the clock or the time zone changes.
        NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)
            .sink { [weak self] _ in self?.refreshToday() }
            .store(in: &subscriptions)
    }

    // MARK: - Loading

    /// Reads everything again. When that fails, the last picture stays, because an empty one would wipe
    /// the widgets, the reminders and the next backup.
    func reload() {
        do {
            let log = try repository.load()
            entries = log.entries
            show(log)
            recalculate()
        } catch {
            trouble = Trouble(messageKey: "common.load_failed") { [weak self] in self?.reload() }
        }
    }

    private func show(_ log: StoredLog) {
        symptomTypes = log.symptomTypes.filter { !$0.isArchived }
        knownTypes = Dictionary(log.symptomTypes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        allMedications = log.medications
        medications = log.medications.filter { !$0.isArchived }
        doses = log.doses
        stages = log.stages
        birthControlHistory = log.birthControl
    }

    /// Call when the app comes back to the front, since a night may have passed.
    func refreshToday(_ day: CalendarDay = .today) {
        guard day != today else { return }
        today = day
        recalculate()
    }

    /// Works everything out again from what is in memory.
    func recalculate() {
        let observations = entries.values.map(\.observation)
        let pauses = LifeStageItem.pauses(in: stages)
        let fresh = CycleEngine.cycles(from: observations, pauses: pauses)
        if fresh != syncedCycles, repository.syncCycles(fresh) {
            syncedCycles = fresh
            excludedStarts = (try? repository.excludedStarts()).map(Set.init) ?? excludedStarts
        }
        cycles = CycleEngine.cycles(from: observations, excluding: excludedStarts, pauses: pauses)
        statistics = CycleEngine.statistics(
            for: cycles,
            defaults: settings.cycleDefaults,
            minimumSpread: situation.minimumSpread
        )
        let canEstimate = settings.showsPredictions && !situation.pausesEstimates
        forecast = canEstimate
            ? CycleEngine.forecast(
                cycles: cycles,
                observations: observations,
                today: today,
                statistics: statistics,
                lutealLength: settings.cycleDefaults.lutealLength
            )
            : CycleForecast()
        pastOvulations = Dictionary(uniqueKeysWithValues: cycles.filter { !$0.isPaused }.compactMap { cycle in
            cycle.nextStart.map {
                (cycle.start, CycleEngine.pastOvulation(
                    in: cycle,
                    nextStart: $0,
                    observations: observations,
                    lutealLength: settings.cycleDefaults.lutealLength
                ))
            }
        })
        publish()
    }

    /// Hands the new picture to widgets and notifications.
    private func publish() {
        snapshots.write(WidgetSnapshotBuilder.snapshot(from: self))
        let plan = ReminderPlanner.plan(
            settings: settings.reminders,
            forecast: forecast,
            showsFertility: showsFertility,
            medications: medications,
            birthControl: birthControl,
            lastInjection: lastInjection,
            lastBackup: settings.lastBackup
        )
        // Wait for the older plan to stop, so it can't add a reminder after the newer one has cleared the list.
        let older = reminderTask
        older?.cancel()
        reminderTask = Task { [notifications] in
            await older?.value
            await notifications.replaceAll(with: plan)
        }
    }

    // MARK: - Writing days

    /// `false` when the days couldn't be saved. They're then waiting in `trouble`.
    @discardableResult
    func save(_ entry: DayEntry) -> Bool {
        guard entry != self.entry(on: entry.day) else { return true }
        return write([entry])
    }

    @discardableResult
    func change(_ day: CalendarDay, _ edit: (inout DayEntry) -> Void) -> Bool {
        var entry = entry(on: day)
        edit(&entry)
        return save(entry)
    }

    func write(_ changed: [DayEntry]) -> Bool {
        let before = changed.map { entry(on: $0.day) }
        guard repository.saveDays(changed) else {
            trouble = Trouble(messageKey: "common.save_failed") { [weak self] in _ = self?.write(changed) }
            return false
        }
        for entry in changed {
            entries[entry.day] = entry.isEmpty ? nil : entry
        }
        undo = UndoStep(before: before)
        recalculate()
        return true
    }

    func tryAgain() {
        let waiting = trouble
        trouble = nil
        waiting?.retry()
    }

    func dropTrouble() {
        trouble = nil
    }

    func delete(_ day: CalendarDay) {
        let before = entry(on: day)
        guard repository.deleteDay(day) else {
            trouble = Trouble(messageKey: "common.save_failed") { [weak self] in self?.delete(day) }
            return
        }
        entries[day] = nil
        doses[day] = nil
        undo = UndoStep(before: [before])
        recalculate()
    }

    /// Marks several days at once. Days that already have a flow level keep it.
    @discardableResult
    func setPeriodDays(_ days: Set<CalendarDay>, in range: [CalendarDay]) -> Bool {
        let changed = range.compactMap { day -> DayEntry? in
            var entry = self.entry(on: day)
            if days.contains(day), !entry.flow.isBleeding {
                entry.answeredFlow = .medium
            } else if !days.contains(day), entry.flow.isBleeding {
                entry.answeredFlow = nil
            } else {
                return nil
            }
            return entry
        }
        return changed.isEmpty || write(changed)
    }

    /// "Still going": fills the days since the last bleeding, today included.
    func continuePeriod() {
        guard let cycle = currentCycle else { return }
        let days = (1 ... max(today - cycle.periodEnd, 1)).map { cycle.periodEnd + $0 }
        setPeriodDays(Set(days), in: days)
    }

    /// "It's over": the last bleeding day logged was the last one.
    func endPeriod() {
        change(today) { $0.answeredFlow = FlowLevel.none }
    }

    // MARK: - Undo

    /// The days as they were before a change.
    struct UndoStep: Equatable, Identifiable {
        let id = UUID()
        let before: [DayEntry]
    }

    func takeBack() {
        guard let step = undo, write(step.before) else { return }
        undo = nil
    }

    func forgetUndo() {
        undo = nil
    }

    // MARK: - Writing everything else

    /// Saves something that isn't a day and reads the log again.
    @discardableResult
    func persist(_ work: @escaping (LogRepository) -> Bool) -> Bool {
        let isSaved = work(repository)
        if isSaved {
            reload()
        } else {
            trouble = Trouble(messageKey: "common.save_failed") { [weak self] in _ = self?.persist(work) }
        }
        return isSaved
    }

    func setExcluded(_ isExcluded: Bool, cycle: CycleSpan) {
        if persist({ $0.setExcluded(isExcluded, cycleStarting: cycle.start) }) {
            excludedStarts = excludedStarts.subtracting([cycle.start]).union(isExcluded ? [cycle.start] : [])
            recalculate()
        }
    }

    @discardableResult
    func addSymptom(named name: String, category: SymptomCategory) -> SymptomType? {
        let symptom = repository.addSymptom(named: name, category: category)
        reload()
        return symptom
    }

    func removeSymptom(id: String) {
        persist { $0.archiveSymptom(id: id) }
    }
}
