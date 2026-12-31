//
//  ReminderTests.swift
//  CycleOneTests
//

@testable import CycleOne
import UserNotifications
import XCTest

@MainActor
final class ReminderPlannerTests: XCTestCase {
    private var settings = ReminderSettings()
    private let start = CalendarDay(year: 2026, month: 7, day: 20)

    override func setUp() async throws {
        L10nTesting.use(.english)
        settings = ReminderSettings()
        settings.isDiscreet = false
    }

    private func cycle(_ start: CalendarDay) -> PredictedCycle {
        PredictedCycle(
            periodStart: start,
            periodLength: 5,
            spread: 3,
            startRange: start - 3 ... start + 3,
            ovulation: OvulationEstimate(day: start - 14, basis: .calendar, margin: 0, earliest: start - 28)
        )
    }

    /// 9:00 on the given day.
    private func plan(
        at day: CalendarDay,
        upcoming: [CalendarDay],
        showsFertility: Bool = true,
        medications: [MedicationItem] = [],
        birthControl: BirthControlPlan? = nil,
        backupAnchor: CalendarDay? = nil
    ) -> [PlannedReminder] {
        ReminderPlanner.plan(
            settings: settings,
            forecast: CycleForecast(
                upcoming: upcoming.map(cycle),
                expectedStart: upcoming.first,
                expectedUntil: upcoming.first.map { $0 + 3 }
            ),
            showsFertility: showsFertility,
            medications: medications,
            birthControl: birthControl,
            backupAnchor: backupAnchor,
            now: day.midnight().addingTimeInterval(9 * 3600)
        )
    }

    func testNothingIsPlannedWhileEverythingIsOff() {
        XCTAssertTrue(plan(at: start - 10, upcoming: [start]).isEmpty)
    }

    func testAReminderForEveryComingPeriod() {
        settings.beforePeriod = true
        settings.daysBeforePeriod = 3
        let reminders = plan(at: start - 10, upcoming: [start, start + 28])
        XCTAssertEqual(reminders.map(\.id), ["period-2026-07-17", "period-2026-08-14"])
        XCTAssertEqual(reminders[0].body, "Your period is likely to start in 3 days.")
        XCTAssertEqual(reminders[0].minutes, 480)
    }

    func testTimesThatHavePassedAreLeftOut() {
        settings.beforePeriod = true
        settings.minutes = 8 * 60
        XCTAssertTrue(plan(at: start - 1, upcoming: [start]).isEmpty)
        settings.minutes = 10 * 60
        XCTAssertEqual(plan(at: start - 1, upcoming: [start]).count, 1)
        XCTAssertTrue(plan(at: start, upcoming: [start]).isEmpty)
    }

    func testFertileReminderFollowsTheFertilitySwitch() {
        settings.beforeFertileWindow = true
        let shown = plan(at: start - 28, upcoming: [start])
        XCTAssertEqual(shown.map(\.id), ["fertile-2026-06-30"])
        XCTAssertEqual(shown[0].body, "Your fertile window is likely to start tomorrow.")
        XCTAssertTrue(plan(at: start - 28, upcoming: [start], showsFertility: false).isEmpty)
    }

    func testLateReminderWaitsUntilTheLikelyRangeIsOver() {
        settings.whenLate = true
        XCTAssertEqual(plan(at: start - 5, upcoming: [start, start + 28]).map(\.id), ["late-2026-07-24"])
        XCTAssertTrue(plan(at: start, upcoming: []).isEmpty)
    }

    func testDailyRemindersRepeat() {
        settings.dailyLog = true
        settings.dailyLogMinutes = 21 * 60 + 5
        let iron = MedicationItem(id: UUID(), name: "Iron", hour: 7, minute: 45)
        let zinc = MedicationItem(id: UUID(), name: "Zinc", isReminderOn: false)
        let reminders = plan(at: start, upcoming: [], medications: [iron, zinc])
        XCTAssertEqual(reminders.map(\.id), ["log", "medication-\(iron.id.uuidString)"])
        XCTAssertEqual(reminders[1].body, "Time for Iron.")
        XCTAssertEqual(reminders[0].dateComponents, DateComponents(hour: 21, minute: 5))
        XCTAssertEqual(reminders[1].dateComponents, DateComponents(hour: 7, minute: 45))
    }

    func testDiscreetRemindersGiveNothingAway() {
        settings.isDiscreet = true
        settings.beforePeriod = true
        settings.beforeFertileWindow = true
        settings.whenLate = true
        let pill = MedicationItem(id: UUID(), name: "Iron")
        let bodies = Set(plan(at: start - 28, upcoming: [start], medications: [pill]).map(\.body))
        XCTAssertEqual(bodies, ["You have something to look at."])
    }

    func testBirthControlReminders() {
        let ring = BirthControlPlan(method: .ring, start: start - 21)
        let steps = plan(at: start - 5, upcoming: [], birthControl: ring)
        XCTAssertEqual(steps.count, ReminderPlanner.birthControlSteps)
        XCTAssertEqual(steps[0].id, "birth-control-2026-07-20")
        XCTAssertEqual(steps.prefix(2).map(\.body), ["Take the ring out", "Insert a new ring"])
        XCTAssertEqual(steps[0].minutes, 540)

        var implant = BirthControlPlan(method: .implant, start: start - 21)
        implant.replaceOn = start + 700
        let due = plan(at: start, upcoming: [], birthControl: implant)
        XCTAssertEqual(Set(due.map(\.body)), ["Time to replace it"])
        XCTAssertEqual(due.first?.day, start + 700)
        implant.isReminderOn = false
        XCTAssertTrue(plan(at: start, upcoming: [], birthControl: implant).isEmpty)
    }

    func testThePillComesBackEveryDay() {
        var pill = BirthControlPlan(method: .pill, start: start)
        pill.minutes = 1300
        let reminder = plan(at: start, upcoming: [], birthControl: pill)
        XCTAssertEqual(reminder.map(\.id), ["pill"])
        XCTAssertNil(reminder[0].day)
        XCTAssertEqual(reminder[0].minutes, 1300)
        XCTAssertEqual(reminder[0].body, "Time for your pill, unless you're on your break.")
        pill.rhythm = 28
        XCTAssertEqual(plan(at: start, upcoming: [], birthControl: pill)[0].body, "Time for your pill.")
        settings.isDiscreet = true
        XCTAssertEqual(plan(at: start, upcoming: [], birthControl: pill)[0].body, "You have something to look at.")
        pill.isReminderOn = false
        XCTAssertTrue(plan(at: start, upcoming: [], birthControl: pill).isEmpty)
    }

    /// Counted from the day it was switched on or the last backup. Counting from today would push it away every time.
    func testTheBackupReminderComesOnceAMonth() {
        settings.backup = true
        func days(_ anchor: CalendarDay?) -> [Int] {
            plan(at: start, upcoming: [], backupAnchor: anchor).compactMap { $0.day.map { $0 - start } }
        }
        XCTAssertEqual(days(start - 10), [20, 50, 80])
        XCTAssertEqual(days(start - 95), [25, 55])
        // It's nine in the morning, so the one for eight o'clock today is over.
        XCTAssertEqual(days(start - 30), [30, 60])
        XCTAssertEqual(days(nil), [30, 60, 90])
    }

    func testAnInjectionThatIsDueIsMentionedAFewTimes() {
        var injection = BirthControlPlan(method: .injection, start: start - 80)
        XCTAssertEqual(
            plan(at: start, upcoming: [], birthControl: injection).compactMap { $0.day.map { $0 - start } },
            [4, 5, 6]
        )
        injection.start = start - 90
        injection.minutes = 20 * 60
        XCTAssertEqual(
            plan(at: start, upcoming: [], birthControl: injection).compactMap { $0.day.map { $0 - start } },
            [0, 1, 2]
        )
    }

    /// iOS keeps 64 and drops the rest without a word, so the daily ones and the soonest have to come first.
    func testTheSoonestRemindersAreKept() {
        settings.beforePeriod = true
        settings.beforeFertileWindow = true
        settings.dailyLog = true
        let months = (0 ..< 50).map { start + 28 * $0 }
        let reminders = plan(at: start - 28, upcoming: months.reversed())
        XCTAssertEqual(reminders.count, ReminderPlanner.limit)
        XCTAssertEqual(reminders[0].id, "log")
        let days = reminders.compactMap(\.day)
        XCTAssertEqual(days, days.sorted())
        XCTAssertEqual(days.count, 59)
    }

    func testDatedRemindersCarryTheWholeDate() {
        let parts = PlannedReminder(id: "x", body: "", day: start, minutes: 500).dateComponents
        XCTAssertEqual([parts.year, parts.month, parts.day, parts.hour, parts.minute], [2026, 7, 20, 8, 20])
        XCTAssertEqual(parts.calendar?.identifier, .gregorian)
    }
}

@MainActor
final class NotificationServiceTests: XCTestCase {
    private let reminders = [
        PlannedReminder(id: "a", body: "First", day: CalendarDay(year: 2030, month: 1, day: 2), minutes: 60),
        PlannedReminder(id: "b", body: "Second", day: nil, minutes: 0),
    ]

    func testANewPlanReplacesTheOldOne() async throws {
        let center = FakeNotificationCenter()
        let service = NotificationService(center: center)
        await service.replaceAll(with: [reminders[1]])
        await service.replaceAll(with: reminders)

        XCTAssertEqual(center.clearCount, 2)
        XCTAssertEqual(center.requests.map(\.identifier), ["a", "b"])
        XCTAssertEqual(center.requests[0].content.body, "First")
        XCTAssertEqual(center.requests[0].content.title, "CycleOne")
        let dated = try XCTUnwrap(center.requests[0].trigger as? UNCalendarNotificationTrigger)
        XCTAssertFalse(dated.repeats)
        XCTAssertEqual(dated.dateComponents.hour, 1)
        XCTAssertEqual(center.requests[1].trigger?.repeats, true)
    }

    func testOneFailureDoesNotStopTheRest() async {
        let center = FakeNotificationCenter()
        center.addError = CocoaError(.fileNoSuchFile)
        await NotificationService(center: center).replaceAll(with: reminders)
        XCTAssertTrue(center.requests.isEmpty)
        XCTAssertEqual(center.addCount, 2)
    }

    func testACancelledPlanAddsNothing() async {
        let center = FakeNotificationCenter()
        let service = NotificationService(center: center)
        let task = Task { await service.replaceAll(with: reminders) }
        task.cancel()
        await task.value
        XCTAssertTrue(center.requests.isEmpty)
    }

    func testAnErrorCountsAsNoPermission() async {
        let center = FakeNotificationCenter()
        center.permissionError = CocoaError(.userCancelled)
        let isGranted = await NotificationService(center: center).requestPermission()
        XCTAssertFalse(isGranted)
    }
}
