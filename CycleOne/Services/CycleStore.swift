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
    private var confirmedStarts: Set<CalendarDay> = []
    /// `false` until the log has been read once. An empty log that nobody read must not reach the widgets, the
    /// reminders or a backup.
    private(set) var hasLoaded = false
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
        refreshToday(today)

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
            hasLoaded = true
            entries = log.entries
            // The marks on the cycles may have changed too, and they're read along with the next comparison.
            syncedCycles = nil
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
    ///
    /// After a flight west the phone can be a day behind the log. Until it has caught up, today is the day that
    /// was logged last, because a period can't start tomorrow.
    func refreshToday(_ day: CalendarDay = .today) {
        let isBehind = entries.keys.max() == day + 1
        guard today != (isBehind ? day + 1 : day) else { return }
        today = isBehind ? day + 1 : day
        recalculate()
    }

    /// Works everything out again from what is in memory.
    func recalculate() {
        guard hasLoaded else { return }
        let observations = entries.values.map(\.observation)
        let pauses = LifeStageItem.pauses(in: stages)
        let fresh = CycleEngine.cycles(from: observations, pauses: pauses)
        if fresh != syncedCycles, repository.syncCycles(fresh) {
            syncedCycles = fresh
            excludedStarts = (try? repository.starts(marked: \.isExcluded)) ?? excludedStarts
            confirmedStarts = (try? repository.starts(marked: \.isConfirmed)) ?? confirmedStarts
        }
        cycles = CycleEngine.cycles(
            from: observations,
            excluding: excludedStarts,
            confirmed: confirmedStarts,
            pauses: pauses
        )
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
            backupAnchor: settings.backupAnchor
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
        let step = undoStep(for: changed.map(\.day))
        guard isReady, repository.saveDays(changed) else {
            trouble = Trouble(messageKey: "common.save_failed") { [weak self] in _ = self?.write(changed) }
            return false
        }
        for entry in changed {
            entries[entry.day] = entry.isEmpty ? nil : entry
        }
        undo = step
        recalculate()
        return true
    }

    /// Whether there is a log to write to. Without one, a change could replace a day nobody has seen.
    private var isReady: Bool {
        if !hasLoaded { reload() }
        return hasLoaded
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
        let step = undoStep(for: [day], doses: doses[day] ?? [])
        guard isReady, repository.deleteDay(day) else {
            trouble = Trouble(messageKey: "common.save_failed") { [weak self] in self?.delete(day) }
            return
        }
        entries[day] = nil
        doses[day] = nil
        undo = step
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

    // MARK: - Undo

    /// The days as they were before a change, with what goes along when a day or a cycle disappears.
    struct UndoStep: Equatable, Identifiable {
        let id: UUID
        let before: [DayEntry]
        /// What was ticked off on a day that was deleted.
        let doses: Set<UUID>
        let excluded: Set<CalendarDay>
        let confirmed: Set<CalendarDay>
    }

    private func undoStep(for days: [CalendarDay], doses: Set<UUID> = []) -> UndoStep {
        UndoStep(
            id: UUID(),
            before: days.map { entry(on: $0) },
            doses: doses,
            excluded: excludedStarts,
            confirmed: confirmedStarts
        )
    }

    func takeBack() {
        guard let step = undo, write(step.before) else { return }
        undo = nil
        if let day = step.before.first?.day, !step.doses.isEmpty {
            persist { $0.restoreDoses(step.doses, on: day) }
        }
        for cycle in cycles where step.excluded.contains(cycle.start) && !cycle.isExcluded {
            setExcluded(true, cycle: cycle)
        }
        for cycle in cycles where step.confirmed.contains(cycle.start) && !cycle.isConfirmed {
            confirmLength(of: cycle)
        }
    }

    func forgetUndo() {
        undo = nil
    }

    // MARK: - Writing everything else

    /// Saves something that isn't a day and reads the log again.
    /// - Parameter retry: What "Try again" does, for changes with more to them than the saving.
    @discardableResult
    func persist(_ work: @escaping (LogRepository) -> Bool, orTry retry: (() -> Void)? = nil) -> Bool {
        let isSaved = isReady && work(repository)
        if isSaved {
            reload()
        } else {
            let again: () -> Void = { [weak self] in _ = self?.persist(work) }
            trouble = Trouble(messageKey: "common.save_failed", retry: retry ?? again)
        }
        return isSaved
    }
}

extension CycleStore {
    /// Something the user has to hear about.
    struct Trouble: Equatable {
        let id: UUID
        let messageKey: String
        /// Does what failed once more. It holds on to what was typed, so trying again loses nothing.
        let retry: () -> Void

        init(messageKey: String, retry: @escaping () -> Void) {
            id = UUID()
            self.messageKey = messageKey
            self.retry = retry
        }

        static func == (lhs: Trouble, rhs: Trouble) -> Bool {
            lhs.id == rhs.id
        }
    }
}
