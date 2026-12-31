//
//  CycleStoreTests.swift
//  CycleOneTests
//

@testable import CycleOne
import XCTest

@MainActor
final class CycleStoreTests: XCTestCase {
    private var world = TestWorld()
    private let today = TestWorld.today

    override func setUp() async throws {
        world = TestWorld()
    }

    /// Settings changes arrive on the next turn of the main queue.
    private func settle() async {
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        await world.store.reminderTask?.value
    }

    func testMarkingDaysKeepsExistingFlowLevels() {
        world.log(daysAgo: 3) { $0.flow = .heavy }
        world.log(daysAgo: 1) { $0.flow = .light }
        world.store.setPeriodDays([today - 3, today - 2], in: [today - 3, today - 2, today - 1, today])
        XCTAssertEqual(world.store.entry(on: today - 3).flow, .heavy)
        XCTAssertEqual(world.store.entry(on: today - 2).flow, .medium)
        XCTAssertEqual(world.store.entry(on: today - 1).flow, .none)
        XCTAssertEqual(world.store.entry(on: today).flow, .none)
        XCTAssertEqual(world.store.currentCycle?.start, today - 3)
    }

    /// Version 1.0 counted from the wrong end, so a period 18 days away showed as 18 days overdue.
    func testAPeriodStillToComeIsNotLate() {
        world.logPeriods(startingDaysAgo: [66, 38, 10])
        XCTAssertEqual(world.store.forecast.next?.periodStart, today + 18)
        XCTAssertEqual(CycleSummary.countdown(on: today, in: world.store), "Period likely in 18 days")
    }

    func testCountdownWords() {
        world.logPeriods(startingDaysAgo: [30, 2])
        let start = today - 2
        func words(_ day: Int) -> String {
            CycleSummary.countdown(on: start + day, in: world.store)
        }
        XCTAssertEqual(words(0), "Day 1 of your period")
        XCTAssertEqual(words(4), "Day 5 of your period")
        XCTAssertEqual(words(27), "Period likely tomorrow")
        XCTAssertEqual(words(28), "Period likely today")
        XCTAssertEqual(words(29), "Period 1 day late")
        XCTAssertEqual(words(33), "Period 5 days late")
    }

    func testCalendarMarks() {
        world.logPeriods(startingDaysAgo: [38, 10])
        let store = world.store
        XCTAssertTrue(store.isPredictedPeriod(today + 18))
        XCTAssertTrue(store.isPredictedPeriod(today + 22))
        XCTAssertFalse(store.isPredictedPeriod(today + 23))
        XCTAssertFalse(store.isPredictedPeriod(today - 10))
        XCTAssertTrue(store.isOvulation(today + 4))
        XCTAssertTrue(store.isFertile(today - 1))
        XCTAssertTrue(store.isFertile(today + 5))
        XCTAssertFalse(store.isFertile(today + 6))
    }

    func testHidingFertilityHidesItEverywhere() async {
        world.logPeriods(startingDaysAgo: [38, 10])
        world.settings.showsFertility = false
        await settle()
        XCTAssertFalse(world.store.isOvulation(today + 4))
        XCTAssertFalse(world.store.isFertile(today + 4))
        XCTAssertNil(CycleSummary.ring(for: world.store)?.ovulation)
        XCTAssertNotNil(world.store.forecast.next)
    }

    func testTurningEstimatesOffKeepsTheLog() async {
        world.logPeriods(startingDaysAgo: [38, 10])
        world.settings.showsPredictions = false
        await settle()
        XCTAssertNil(world.store.forecast.next)
        XCTAssertNil(world.store.phase(on: today))
        XCTAssertEqual(CycleSummary.countdown(on: today, in: world.store), "")
        XCTAssertEqual(CycleSummary.ring(for: world.store), RingModel(length: 28, periodLength: 5))
        XCTAssertEqual(world.store.cycles.count, 2)
    }

    func testNoRingWithoutARecentPeriod() async {
        XCTAssertNil(CycleSummary.ring(for: world.store))
        world.logPeriods(startingDaysAgo: [120])
        XCTAssertNil(CycleSummary.ring(for: world.store))
        world.settings.showsPredictions = false
        await settle()
        XCTAssertNil(CycleSummary.ring(for: world.store))
    }

    func testANewDayMovesEverythingAlong() {
        world.logPeriods(startingDaysAgo: [38, 10])
        world.store.refreshToday(today)
        XCTAssertEqual(world.store.forecast.daysLate, 0)
        world.store.refreshToday(today + 20)
        XCTAssertEqual(world.store.today, today + 20)
        XCTAssertEqual(world.store.forecast.daysLate, 2)
    }

    func testExcludingACycle() throws {
        world.logPeriods(startingDaysAgo: [98, 58, 30, 2])
        XCTAssertEqual(world.store.statistics.usedLengths, [40, 28, 28])
        let cycle = try XCTUnwrap(world.store.cycles.first)
        world.store.setExcluded(true, cycle: cycle)
        XCTAssertEqual(world.store.statistics.usedLengths, [28, 28])
        XCTAssertEqual(world.store.cycles.map(\.isExcluded), [true, false, false, false])
        world.store.setExcluded(false, cycle: cycle)
        XCTAssertEqual(world.store.statistics.usedLengths, [40, 28, 28])
    }

    func testSymptomNames() throws {
        let custom = try XCTUnwrap(world.store.addSymptom(named: "Zinging", category: .physical))
        world.log(daysAgo: 0) { $0.symptoms = [custom.id, "acne", "gone"] }
        XCTAssertEqual(world.store.symptoms(on: today).map(\.title), ["Acne", "Zinging", "gone"])
        world.store.removeSymptom(id: custom.id)
        XCTAssertFalse(world.store.symptomTypes.contains(custom))
        XCTAssertEqual(world.store.symptom(id: custom.id).title, "Zinging")
    }

    func testTickingOffMedication() {
        let pill = MedicationItem(id: UUID(), name: "Pill")
        world.store.saveMedication(pill)
        world.store.toggleTaken(pill, on: today)
        XCTAssertEqual(world.store.doses[today], [pill.id])
        world.store.toggleTaken(pill, on: today)
        XCTAssertNil(world.store.doses[today])
        world.store.deleteMedication(id: pill.id)
        XCTAssertTrue(world.store.medications.isEmpty)
    }

    func testDeleting() {
        world.logPeriods(startingDaysAgo: [10])
        world.store.delete(today - 10)
        XCTAssertEqual(world.store.currentCycle?.start, today - 9)
        world.store.deleteEverything()
        XCTAssertTrue(world.store.entries.isEmpty)
        XCTAssertNil(world.store.currentCycle)
    }

    func testCyclesContainingADay() {
        world.logPeriods(startingDaysAgo: [38, 10])
        XCTAssertEqual(world.store.cycle(containing: today - 20)?.start, today - 38)
        XCTAssertNil(world.store.cycle(containing: today - 50))
        XCTAssertEqual(world.store.completedCycles.count, 1)
    }

    /// Version 1.0 had the switches but never scheduled anything.
    func testRemindersFollowTheLog() async throws {
        world.settings.reminders.beforePeriod = true
        world.settings.reminders.isDiscreet = false
        await settle()
        XCTAssertTrue(world.center.requests.isEmpty)

        // Real dates, because reminders in the past are dropped.
        let now = CalendarDay.today
        world.store.refreshToday(now)
        world.store.setPeriodDays([now - 5], in: [now - 5])
        await settle()
        let first = try XCTUnwrap(world.center.requests.first)
        XCTAssertEqual(first.identifier, "period-\((now + 22).isoString)")
        XCTAssertEqual(first.content.body, "Your period is likely to start tomorrow.")

        world.store.deleteEverything()
        await settle()
        XCTAssertTrue(world.center.requests.isEmpty)
    }

    func testWidgetsGetTheNewPicture() throws {
        world.logPeriods(startingDaysAgo: [38, 10])
        let snapshot = try XCTUnwrap(world.snapshots.read())
        XCTAssertEqual(snapshot.ring?.length, 28)
        XCTAssertEqual(snapshot.day(on: today)?.title, "Day 11")
        XCTAssertEqual(snapshot.day(on: today)?.detail, "Period likely in 18 days")
        XCTAssertEqual(snapshot.day(on: today)?.offset, 10)
        XCTAssertNil(snapshot.day(on: today - 1))
        XCTAssertEqual(snapshot.days.count, WidgetSnapshotBuilder.daysAhead)

        world.store.deleteEverything()
        XCTAssertNil(world.snapshots.read()?.ring)
        XCTAssertFalse(try XCTUnwrap(world.snapshots.read()).placeholder.isEmpty)
    }

    func testPermissionAnswerIsPassedOn() async {
        let granted = await world.store.requestNotificationPermission()
        XCTAssertTrue(granted)
        world.center.isGranted = false
        let denied = await world.store.requestNotificationPermission()
        XCTAssertFalse(denied)
    }

    func testAPeriodStartingTodayIsExpectedToLast() {
        world.logPeriods(startingDaysAgo: [28])
        world.log(daysAgo: 0) { $0.flow = .medium }
        XCTAssertEqual(CycleSummary.ring(for: world.store)?.periodLength, 5)
        world.store.refreshToday(today + 9)
        XCTAssertEqual(CycleSummary.ring(for: world.store)?.periodLength, 1)
    }

    func testSharedServicesUseWhatTheyAreGiven() {
        let services = AppServices(persistence: world.persistence, defaults: world.defaults, arguments: [])
        XCTAssertFalse(services.lock.isLocked)
        world.defaults.set(true, forKey: AppSettings.Key.appLock)
        XCTAssertTrue(AppServices(persistence: world.persistence, defaults: world.defaults, arguments: []).lock
            .isLocked)
    }
}
