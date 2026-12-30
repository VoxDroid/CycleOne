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
    var permissionError: Error?
    var addError: Error?
    private(set) var requests: [UNNotificationRequest] = []
    private(set) var clearCount = 0
    private(set) var addCount = 0

    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        if let permissionError { throw permissionError }
        return isGranted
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

    init() {
        let suite = "tests-" + UUID().uuidString
        defaults = UserDefaults(suiteName: suite) ?? .standard
        settings = AppSettings(defaults: defaults)
        snapshots = WidgetSnapshotStore(suiteName: suite + "-widget")
        L10nTesting.use(.english)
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
        UserDefaults.standard.set(language.rawValue, forKey: AppLanguage.storageKey)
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
