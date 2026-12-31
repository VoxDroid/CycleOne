//
//  StoreChangeTests.swift
//  CycleOneTests
//

@testable import CycleOne
import XCTest

/// Taking changes back, what happens when saving fails, and what follows a change.
@MainActor
final class StoreChangeTests: XCTestCase {
    private var world = TestWorld()
    private let today = TestWorld.today

    override func setUp() async throws {
        world = TestWorld()
    }

    // MARK: Undo

    func testTakingAChangeBack() {
        world.log(daysAgo: 1) { $0.flow = .light }
        world.store.change(today - 1) { $0.flow = .heavy }
        XCTAssertEqual(world.store.undo?.before.first?.flow, .light)
        world.store.takeBack()
        XCTAssertEqual(world.store.entry(on: today - 1).flow, .light)
        XCTAssertNil(world.store.undo)
        world.store.takeBack()
        XCTAssertEqual(world.store.entry(on: today - 1).flow, .light)
    }

    func testTakingADeletedDayAndAWholePeriodBack() {
        world.log(daysAgo: 1) { $0.notes = "Keep me" }
        world.store.delete(today - 1)
        XCTAssertTrue(world.store.entry(on: today - 1).isEmpty)
        world.store.takeBack()
        XCTAssertEqual(world.store.entry(on: today - 1).notes, "Keep me")

        world.logPeriods(startingDaysAgo: [20])
        XCTAssertEqual(world.store.undo?.before.count, 5)
        world.store.takeBack()
        XCTAssertTrue(world.store.cycles.isEmpty)
    }

    func testSavingWithoutAChangeLeavesNothingToTakeBack() {
        XCTAssertTrue(world.store.save(DayEntry(day: today)))
        XCTAssertNil(world.store.undo)
        world.log(daysAgo: 0) { $0.pain = 3 }
        world.store.forgetUndo()
        XCTAssertNil(world.store.undo)
    }

    func testUndoSaysWhatChanged() throws {
        world.log(daysAgo: 0) { $0.pain = 3 }
        XCTAssertEqual(try UndoBar.text(for: XCTUnwrap(world.store.undo)), "Jun 15 changed")
        world.logPeriods(startingDaysAgo: [20])
        XCTAssertEqual(try UndoBar.text(for: XCTUnwrap(world.store.undo)), "5 days changed")
    }

    // MARK: Trouble

    func testNothingIsLostWhenSavingFails() throws {
        world.log(daysAgo: 1) { $0.flow = .light }
        world.breakStorage()

        XCTAssertFalse(world.store.change(today) { $0.notes = "Typed for a minute" })
        XCTAssertEqual(world.store.trouble?.messageKey, "common.save_failed")
        XCTAssertTrue(world.store.entry(on: today).isEmpty, "The screen shows what is really stored")
        let first = world.store.trouble
        world.store.tryAgain()
        XCTAssertNotNil(world.store.trouble)
        XCTAssertNotEqual(world.store.trouble, first)

        try world.repairStorage()
        world.store.tryAgain()
        XCTAssertNil(world.store.trouble)
        XCTAssertEqual(world.store.entry(on: today).notes, "Typed for a minute")
        XCTAssertEqual(try world.repository.entries()[today]?.notes, "Typed for a minute")
        world.store.tryAgain()
        world.store.dropTrouble()
        XCTAssertNil(world.store.trouble)
    }

    func testEveryKindOfChangeReportsTrouble() throws {
        world.logPeriods(startingDaysAgo: [38, 10])
        let cycle = try XCTUnwrap(world.store.cycles.first)
        let before = world.store.entries
        world.breakStorage()

        let changes: [(String, (CycleStore) -> Void)] = [
            ("delete", { $0.delete(self.today - 10) }),
            ("exclude", { $0.setExcluded(true, cycle: cycle) }),
            ("medication", { $0.saveMedication(MedicationItem(id: UUID(), name: "Iron")) }),
            ("situation", { $0.setSituation(.pregnant, from: self.today) }),
            ("everything", { $0.deleteEverything() }),
            ("reload", { $0.reload() }),
        ]
        for (name, change) in changes {
            world.store.dropTrouble()
            change(world.store)
            XCTAssertNotNil(world.store.trouble, name)
            world.store.tryAgain()
            XCTAssertNotNil(world.store.trouble, "\(name), again")
            XCTAssertEqual(world.store.entries, before, name)
        }
        XCTAssertEqual(world.store.trouble?.messageKey, "common.load_failed")
        XCTAssertNil(world.store.addSymptom(named: "New", category: .other))
    }

    // MARK: Is it still going?

    func testAskingWhetherAPeriodGoesOn() {
        func isAsking() -> Bool {
            world.store.isWonderingAboutPeriod
        }
        XCTAssertFalse(isAsking())
        world.logPeriods(startingDaysAgo: [2], length: 2)
        XCTAssertTrue(isAsking())
        world.store.continuePeriod()
        XCTAssertEqual(world.store.currentCycle?.periodEnd, today)
        XCTAssertFalse(isAsking())
        world.store.takeBack()
        world.store.endPeriod()
        XCTAssertFalse(isAsking())
        XCTAssertEqual(world.store.currentCycle?.isPeriodOver, true)

        world = TestWorld()
        world.logPeriods(startingDaysAgo: [8], length: 5)
        XCTAssertFalse(isAsking(), "Four days after a period of the usual length it's over")
        world = TestWorld()
        world.logPeriods(startingDaysAgo: [7], length: 1)
        XCTAssertTrue(isAsking(), "One day is short for a period, so the rest was probably not logged")
        // Days with an answer keep it.
        world.log(daysAgo: 5) { $0.flow = .spotting }
        world.store.continuePeriod()
        XCTAssertEqual(world.store.entry(on: today - 5).flow, .spotting)
        XCTAssertEqual(world.store.entry(on: today - 4).flow, .medium)
        world = TestWorld()
        world.logPeriods(startingDaysAgo: [11], length: 11)
        XCTAssertFalse(isAsking(), "After ten days it isn't asked again")
        world.store.takeBack()
        world.store.continuePeriod()
        XCTAssertTrue(world.store.entries.isEmpty)
    }

    // MARK: Taking it back

    func testUndoBringsBackWhatWentAlongWithADay() {
        world.logPeriods(startingDaysAgo: [66, 38, 10])
        let iron = MedicationItem(id: UUID(), name: "Iron")
        world.store.saveMedication(iron)
        world.store.toggleTaken(iron, on: today - 10)
        world.store.delete(today - 10)
        XCTAssertTrue(world.store.medicationsTaken(on: today - 10).isEmpty)
        world.store.takeBack()
        XCTAssertEqual(world.store.medicationsTaken(on: today - 10), [iron])

        let middle = world.store.cycles[1]
        world.store.setExcluded(true, cycle: middle)
        world.store.confirmLength(of: middle)
        world.store.setPeriodDays([], in: (0 ..< 5).map { middle.start + $0 })
        XCTAssertEqual(world.store.cycles.count, 2)
        world.store.takeBack()
        XCTAssertEqual(world.store.cycles.map(\.isExcluded), [false, true, false])
        XCTAssertEqual(world.store.cycles.map(\.isConfirmed), [false, true, false])
        XCTAssertNil(world.store.undo)
    }

    /// The log of a day was written in Tokyo, and in Los Angeles it's still the day before.
    func testFlyingWestKeepsTheDayOfTheLog() {
        world.logPeriods(startingDaysAgo: [0], length: 1)
        world.store.refreshToday(today - 1)
        XCTAssertEqual(world.store.today, today)
        world.store.refreshToday(today)
        XCTAssertEqual(world.store.today, today)
        world.store.refreshToday(today + 1)
        XCTAssertEqual(world.store.today, today + 1)
        XCTAssertEqual(world.store.currentCycle?.start, today)
    }

    // MARK: What follows a change

    /// Version 1.0 had the switches but never scheduled anything.
    func testRemindersFollowTheLog() async throws {
        world.settings.reminders.beforePeriod = true
        world.settings.reminders.isDiscreet = false
        await world.settle()
        XCTAssertTrue(world.center.requests.isEmpty)

        // Real dates, because reminders in the past are dropped.
        let now = CalendarDay.today
        world.store.refreshToday(now)
        world.store.setPeriodDays([now - 5], in: [now - 5])
        await world.settle()
        let first = try XCTUnwrap(world.center.requests.first)
        XCTAssertEqual(first.identifier, "period-\((now + 22).isoString)")
        XCTAssertEqual(first.content.body, "Your period is likely to start tomorrow.")

        world.store.deleteEverything()
        await world.settle()
        XCTAssertTrue(world.center.requests.isEmpty)
    }

    func testWidgetsGetTheNewPicture() throws {
        world.logPeriods(startingDaysAgo: [38, 10])
        let snapshot = try XCTUnwrap(world.snapshots.read())
        XCTAssertEqual(snapshot.ring?.length, 28)
        XCTAssertEqual(snapshot.day(on: today)?.title, "Day 11")
        XCTAssertEqual(snapshot.day(on: today)?.detail, "Period likely in 18 days")
        XCTAssertEqual(snapshot.day(on: today)?.offset, 10)
        XCTAssertEqual(snapshot.ringLabel, "Your cycle. Details are hidden.")
        XCTAssertNil(snapshot.day(on: today - 1))
        XCTAssertEqual(snapshot.days.count, WidgetSnapshotBuilder.daysAhead)

        // Nothing is promised past the day a forecast goes stale.
        world.store.refreshToday(today + 60)
        XCTAssertEqual(world.snapshots.read()?.days.last?.day, today + 79)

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
        var may = await world.store.mayNotify()
        XCTAssertTrue(may)
        world.center.hasBeenDenied = true
        may = await world.store.mayNotify()
        XCTAssertFalse(may)
    }
}
