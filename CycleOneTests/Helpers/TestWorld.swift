//
//  TestWorld.swift
//  CycleOneTests
//

import CoreData
@testable import CycleOne
import UserNotifications
import XCTest

/// A stand-in for iOS notifications that remembers what it was asked.
@MainActor
final class FakeNotificationCenter: NotificationScheduling {
    var isGranted = true
    var hasBeenDenied = false
    var permissionError: Error?
    var addError: Error?
    private(set) var requests: [UNNotificationRequest] = []
    private(set) var clearCount = 0
    private(set) var addCount = 0

    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        if let permissionError { throw permissionError }
        return isGranted
    }

    func isDenied() async -> Bool {
        hasBeenDenied
    }

    func add(_ request: UNNotificationRequest) async throws {
        addCount += 1
        if let addError { throw addError }
        requests.append(request)
    }

    func removeAllPendingNotificationRequests() {
        clearCount += 1
        requests = []
    }
}

/// A store in memory with its own settings, so tests never touch the real app or each other.
@MainActor
final class TestWorld {
    static let today = CalendarDay(year: 2026, month: 6, day: 15)

    let persistence = PersistenceController(url: nil)
    let defaults: UserDefaults
    let settings: AppSettings
    let center = FakeNotificationCenter()
    let snapshots: WidgetSnapshotStore
    private(set) lazy var store = CycleStore(
        context: persistence.context,
        settings: settings,
        notifications: NotificationService(center: center),
        snapshots: snapshots,
        today: Self.today
    )

    /// - Parameter isBroken: Takes the storage away, so that everything after it fails to save.
    init(isBroken: Bool = false) {
        let suite = "tests-" + UUID().uuidString
        defaults = UserDefaults(suiteName: suite) ?? .standard
        settings = AppSettings(defaults: defaults)
        snapshots = WidgetSnapshotStore(suiteName: suite + "-widget")
        L10nTesting.use(.english)
        if isBroken { breakStorage() }
    }

    /// From here on nothing can be read or saved, as with a full or damaged phone.
    func breakStorage() {
        _ = store
        let coordinator = persistence.container.persistentStoreCoordinator
        coordinator.persistentStores.forEach { try? coordinator.remove($0) }
    }

    /// Settings changes arrive on the next turn of the main queue.
    func settle() async {
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        await store.reminderTask?.value
    }

    func repairStorage() throws {
        try persistence.container.persistentStoreCoordinator.addPersistentStore(
            ofType: NSInMemoryStoreType,
            configurationName: nil,
            at: nil
        )
    }

    var repository: LogRepository {
        LogRepository(context: persistence.context)
    }

    /// Logs periods of the given length, each starting so many days before today.
    func logPeriods(startingDaysAgo starts: [Int], length: Int = 5) {
        store.setPeriodDays(
            Set(starts.flatMap { start in (0 ..< length).map { Self.today - start + $0 } }),
            in: starts.flatMap { start in (0 ..< length).map { Self.today - start + $0 } }
        )
    }

    func log(daysAgo: Int, _ change: (inout DayEntry) -> Void) {
        var entry = store.entry(on: Self.today - daysAgo)
        change(&entry)
        store.save(entry)
    }
}

@MainActor
enum L10nTesting {
    static func use(_ language: AppLanguage) {
        UserDefaults.app.set(language.rawValue, forKey: AppLanguage.storageKey)
    }
}

@MainActor
func bleeding(_ starts: [Int], length: Int = 5, heavy: Bool = true) -> [DayObservation] {
    starts.flatMap { start in
        (0 ..< length).map {
            DayObservation(day: CalendarDay(number: start + $0), isBleeding: true, isHeavyBleeding: heavy)
        }
    }
}

extension TestWorld {
    /// Something of every kind the app can store.
    func fillCompletely() throws -> (symptom: SymptomType, pill: MedicationItem) {
        let today = Self.today
        logPeriods(startingDaysAgo: [98, 58, 30, 2])
        try store.setExcluded(true, cycle: XCTUnwrap(store.cycles.first))
        let symptom = try XCTUnwrap(store.addSymptom(named: "Itchy ears", category: .physical))
        log(daysAgo: 1) { entry in
            entry.symptoms = [symptom.id, "acne"]
            entry.mood = .calm
            entry.energy = .high
            entry.pain = 0
            entry.temperature = 36.7
            entry.ignoresTemperature = true
            entry.cervicalFluid = .sticky
            entry.ovulationTest = .positive
            entry.pregnancyTest = .negative
            entry.intimacy = .unprotected
            entry.birthControlDone = true
            entry.sleepHours = 8
            entry.notes = "日本語もOK"
        }
        log(daysAgo: 6) { $0.answeredFlow = FlowLevel.none }
        let pill = MedicationItem(id: UUID(), name: "Iron", detail: "65 mg", hour: 6, minute: 5, isReminderOn: false)
        let old = MedicationItem(id: UUID(), name: "Old one")
        for item in [pill, old] {
            store.saveMedication(item)
            store.toggleTaken(item, on: today - 1)
        }
        store.removeMedication(id: old.id)
        store.setSituation(.conceiving, from: today - 40)
        store.saveBirthControl(BirthControlPlan(method: .pill, start: today - 300))
        var device = BirthControlPlan(method: .copperIUD, start: today - 50)
        device.replaceOn = today + 900
        store.saveBirthControl(device)
        settings.cycleDefaults.cycleLength = 31
        return (symptom, pill)
    }
}
