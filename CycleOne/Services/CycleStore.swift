//
//  CycleStore.swift
//  CycleOne
//

import Combine
import CoreData
import Foundation

/// The app's single source of truth: logged days, the cycles they form, and the estimates made from them.
final class CycleStore: ObservableObject {
    @Published private(set) var entries: [CalendarDay: DayEntry] = [:]
    @Published private(set) var cycles: [CycleSpan] = []
    @Published private(set) var statistics = CycleStatistics()
    @Published private(set) var forecast = CycleForecast()
    @Published private(set) var symptomTypes: [SymptomType] = SymptomType.builtIn
    @Published private(set) var medications: [MedicationItem] = []
    @Published private(set) var doses: [CalendarDay: Set<UUID>] = [:]
    @Published private(set) var today: CalendarDay
    @Published var saveFailed = false

    let settings: AppSettings
    private let repository: LogRepository
    private let notifications: NotificationService
    private let snapshots: WidgetSnapshotStore
    private var archivedTypes: [String: SymptomType] = [:]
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
        repository.onFailure = { [weak self] in self?.saveFailed = true }
        repository.numberLegacyDays()
        reload()

        // Settings change what is estimated, shown on widgets and scheduled.
        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.recalculate() }
            .store(in: &subscriptions)
    }

    // MARK: - Loading

    func reload() {
        entries = repository.entries()
        symptomTypes = repository.symptomTypes()
        archivedTypes = Dictionary(grouping: repository.symptomTypes(includingArchived: true), by: \.id)
            .compactMapValues(\.first)
        medications = repository.medications()
        doses = repository.doses()
        recalculate()
    }

    /// Call when the app comes back to the front, since a night may have passed.
    func refreshToday(_ day: CalendarDay = .today) {
        guard day != today else { return }
        today = day
        recalculate()
    }

    private func recalculate() {
        let observations = entries.values.map(\.observation)
        let fresh = CycleEngine.cycles(from: observations)
        repository.syncCycles(fresh)
        cycles = CycleEngine.cycles(from: observations, excluding: Set(repository.excludedStarts()))
        statistics = CycleEngine.statistics(for: cycles, defaults: settings.cycleDefaults)
        forecast = settings.showsPredictions
            ? CycleEngine.forecast(
                cycles: cycles,
                observations: observations,
                today: today,
                defaults: settings.cycleDefaults
            )
            : CycleForecast()
        publish()
    }

    /// Hands the new picture to widgets and notifications.
    private func publish() {
        snapshots.write(WidgetSnapshotBuilder.snapshot(from: self))
        let plan = ReminderPlanner.plan(
            settings: settings.reminders,
            forecast: forecast,
            showsFertility: settings.showsFertility,
            medications: medications
        )
        // Wait for the older plan to stop, so it can't add a reminder after the newer one has cleared the list.
        let older = reminderTask
        older?.cancel()
        reminderTask = Task { [notifications] in
            await older?.value
            await notifications.replaceAll(with: plan)
        }
    }

    // MARK: - Reading

    var currentCycle: CycleSpan? {
        cycles.last
    }

    var completedCycles: [CycleSpan] {
        cycles.filter { $0.nextStart != nil }
    }

    func entry(on day: CalendarDay) -> DayEntry {
        entries[day] ?? DayEntry(day: day)
    }

    func symptom(id: String) -> SymptomType {
        archivedTypes[id] ?? SymptomType(id: id, name: id, category: .other, isCustom: true)
    }

    func symptoms(on day: CalendarDay) -> [SymptomType] {
        entry(on: day).symptoms.map(symptom).sorted { $0.title < $1.title }
    }

    func cycle(containing day: CalendarDay) -> CycleSpan? {
        cycles.last { $0.contains(day) }
    }

    func phase(on day: CalendarDay) -> CyclePhase? {
        guard settings.showsPredictions else { return nil }
        return CycleEngine.phase(
            on: day,
            cycles: cycles,
            forecast: forecast,
            statistics: statistics,
            lutealLength: settings.cycleDefaults.lutealLength
        )
    }

    func isPredictedPeriod(_ day: CalendarDay) -> Bool {
        forecast.upcoming.contains { $0.period.contains(day) } && day >= today && !entry(on: day).flow.isBleeding
    }

    func isFertile(_ day: CalendarDay) -> Bool {
        settings.showsFertility && forecast.upcoming.contains { $0.fertileWindow.contains(day) }
    }

    func isOvulation(_ day: CalendarDay) -> Bool {
        settings.showsFertility && forecast.upcoming.contains { $0.ovulation == day }
    }

    // MARK: - Writing

    func save(_ entry: DayEntry) {
        guard entry != self.entry(on: entry.day) else { return }
        repository.save(entry)
        reload()
    }

    func delete(_ day: CalendarDay) {
        save(DayEntry(day: day))
    }

    /// Marks several days at once. Days that already have a flow level keep it.
    func setPeriodDays(_ days: Set<CalendarDay>, in range: [CalendarDay]) {
        let changed = range.compactMap { day -> DayEntry? in
            var entry = self.entry(on: day)
            if days.contains(day), !entry.flow.isBleeding {
                entry.flow = .medium
            } else if !days.contains(day), entry.flow.isBleeding {
                entry.flow = .none
            } else {
                return nil
            }
            return entry
        }
        repository.saveDays(changed)
        reload()
    }

    func setExcluded(_ isExcluded: Bool, cycle: CycleSpan) {
        repository.setExcluded(isExcluded, cycleStarting: cycle.start)
        recalculate()
    }

    @discardableResult
    func addSymptom(named name: String, category: SymptomCategory) -> SymptomType? {
        let symptom = repository.addSymptom(named: name, category: category)
        reload()
        return symptom
    }

    func removeSymptom(id: String) {
        repository.archiveSymptom(id: id)
        reload()
    }

    func saveMedication(_ medication: MedicationItem) {
        repository.saveMedication(medication)
        reload()
    }

    func deleteMedication(id: UUID) {
        repository.deleteMedication(id: id)
        reload()
    }

    func toggleTaken(_ medication: MedicationItem, on day: CalendarDay) {
        let isTaken = doses[day]?.contains(medication.id) ?? false
        repository.setTaken(!isTaken, medicationID: medication.id, on: day)
        reload()
    }

    func requestNotificationPermission() async -> Bool {
        await notifications.requestPermission()
    }

    func deleteEverything() {
        repository.deleteEverything()
        reload()
    }

    /// Adds the days of a backup to what is here. Where both have the same day, the backup wins.
    func restore(_ backup: Backup) {
        backup.customSymptoms.forEach(repository.restore)
        repository.saveDays(backup.entries)
        backup.medications.forEach(repository.saveMedication)
        for dose in backup.doses {
            repository.setTaken(true, medicationID: dose.medication, on: dose.day)
        }
        reload()
        for start in backup.excludedStarts {
            repository.setExcluded(true, cycleStarting: start)
        }
        recalculate()
    }

    func makeBackup() -> Backup {
        Backup(
            entries: entries.values.sorted { $0.day < $1.day },
            customSymptoms: archivedTypes.values.filter(\.isCustom).sorted { $0.name < $1.name },
            medications: medications,
            doses: doses.flatMap { day, ids in ids.map { Backup.Dose(medication: $0, day: day) } }
                .sorted { ($0.day, $0.medication.uuidString) < ($1.day, $1.medication.uuidString) },
            excludedStarts: cycles.filter(\.isExcluded).map(\.start)
        )
    }
}
