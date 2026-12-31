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

    private func words(_ day: CalendarDay) -> String {
        CycleSummary.words(for: world.store.moment(on: day))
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
        XCTAssertTrue(world.store.setPeriodDays([], in: []))
    }

    /// Version 1.0 counted from the wrong end, so a period 18 days away showed as 18 days overdue.
    func testAPeriodStillToComeIsNotLate() {
        world.logPeriods(startingDaysAgo: [66, 38, 10])
        XCTAssertEqual(world.store.forecast.next?.periodStart, today + 18)
        XCTAssertEqual(words(today), "Period likely in 18 days")
    }

    func testTheWordsForEachDay() {
        XCTAssertEqual(words(today), "")
        world.logPeriods(startingDaysAgo: [30, 2])
        let expected = [
            0: "Day 1 of your period", 4: "Day 5 of your period", 27: "Period likely tomorrow",
            28: "Period likely today", 29: "Period may start any day now", 32: "Period may start any day now",
            33: "Period 5 days late",
        ]
        for (day, text) in expected {
            XCTAssertEqual(words(today - 2 + day), text, "day \(day)")
        }
        XCTAssertEqual(words(today - 20), "", "A cycle that has ended isn't waiting for anything")
    }

    func testCalendarMarks() {
        world.logPeriods(startingDaysAgo: [38, 10])
        let store = world.store
        XCTAssertEqual((17 ... 23).map { store.isPredictedPeriod(today + $0) }, [
            false, true, true, true, true, true, false,
        ])
        XCTAssertFalse(store.isPredictedPeriod(today - 10))
        XCTAssertEqual((-4 ... 8).filter { store.isFertile(today + $0) }, Array(-3 ... 7))
        XCTAssertTrue(store.isOvulation(today + 4))
        XCTAssertFalse(store.isOvulation(today + 5))
        // The cycle that has ended keeps its own estimate.
        XCTAssertTrue(store.isOvulation(today - 24))
        XCTAssertTrue(store.isFertile(today - 25))
        XCTAssertEqual(store.phase(on: today - 24), .ovulation)
        XCTAssertNil(store.phase(on: today + 40))
        XCTAssertNil(store.ovulation(around: today - 60))
        XCTAssertEqual(store.ovulation(around: today + 20)?.day, today + 32)
    }

    /// A day someone answered "no flow" on isn't shown as a likely period day any more.
    func testSayingNoRemovesTheEstimateForThatDay() {
        world.logPeriods(startingDaysAgo: [28])
        XCTAssertTrue(world.store.isPredictedPeriod(today))
        world.store.change(today) { $0.answeredFlow = FlowLevel.none }
        XCTAssertFalse(world.store.isPredictedPeriod(today))
        XCTAssertTrue(world.store.isPredictedPeriod(today + 1))
    }

    func testHidingFertilityHidesItEverywhere() async {
        world.logPeriods(startingDaysAgo: [38, 10])
        world.settings.showsFertility = false
        await world.settle()
        XCTAssertFalse(world.store.isOvulation(today + 4))
        XCTAssertFalse(world.store.isFertile(today + 4))
        XCTAssertNil(CycleSummary.ring(for: world.store)?.ovulation)
        XCTAssertNil(CycleSummary.headline(for: today, in: world.store))
        XCTAssertNotNil(world.store.forecast.next)
    }

    func testTurningEstimatesOffKeepsTheLog() async {
        world.logPeriods(startingDaysAgo: [38, 10])
        world.settings.showsPredictions = false
        await world.settle()
        XCTAssertNil(world.store.forecast.next)
        XCTAssertNil(world.store.phase(on: today))
        XCTAssertNil(world.store.ovulation(around: today))
        XCTAssertFalse(world.store.isOvulation(today - 24))
        XCTAssertEqual(words(today), "")
        XCTAssertEqual(CycleSummary.ring(for: world.store), RingModel(length: 28, periodLength: 5))
        XCTAssertEqual(world.store.cycles.count, 2)
    }

    func testNoRingWithoutARecentPeriod() async {
        XCTAssertNil(CycleSummary.ring(for: world.store))
        world.logPeriods(startingDaysAgo: [120])
        XCTAssertNil(CycleSummary.ring(for: world.store))
        world.settings.showsPredictions = false
        await world.settle()
        XCTAssertNil(CycleSummary.ring(for: world.store))
    }

    func testANewDayMovesEverythingAlong() {
        world.logPeriods(startingDaysAgo: [38, 10])
        world.store.refreshToday(today)
        XCTAssertEqual(world.store.forecast.daysLate, 0)
        world.store.refreshToday(today + 20)
        XCTAssertEqual(world.store.today, today + 20)
        XCTAssertEqual(world.store.forecast.daysLate, 0)
        world.store.refreshToday(today + 23)
        XCTAssertEqual(world.store.forecast.daysLate, 5)
    }

    /// iOS sends this at midnight, also when the app has been open the whole time.
    func testMidnightIsNoticed() {
        XCTAssertNotEqual(world.store.today, .today)
        NotificationCenter.default.post(name: UIApplication.significantTimeChangeNotification, object: nil)
        XCTAssertEqual(world.store.today, .today)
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
        XCTAssertEqual(world.store.symptoms(of: world.store.entry(on: today)).map(\.title), ["Acne", "gone", "Zinging"])
        world.store.removeSymptom(id: custom.id)
        XCTAssertFalse(world.store.symptomTypes.contains(custom))
        XCTAssertEqual(world.store.symptom(id: custom.id).title, "Zinging")
    }

    /// Taking a pill off the list used to erase the days it was taken on.
    func testRemovingMedicationKeepsWhatWasTaken() {
        let pill = MedicationItem(id: UUID(), name: "Pill")
        world.store.saveMedication(pill)
        world.store.toggleTaken(pill, on: today)
        XCTAssertEqual(world.store.doses[today], [pill.id])
        world.store.toggleTaken(pill, on: today)
        XCTAssertNil(world.store.doses[today])
        world.store.toggleTaken(pill, on: today)
        world.store.removeMedication(id: pill.id)
        XCTAssertTrue(world.store.medications.isEmpty)
        XCTAssertEqual(world.store.medicationsTaken(on: today).map(\.name), ["Pill"])
        XCTAssertTrue(world.store.medicationsTaken(on: today - 1).isEmpty)

        let unused = MedicationItem(id: UUID(), name: "Never taken")
        world.store.saveMedication(unused)
        world.store.removeMedication(id: unused.id)
        XCTAssertEqual(world.store.makeBackup().medications.map(\.name), ["Pill"])
    }

    func testDeleting() throws {
        world.logPeriods(startingDaysAgo: [10])
        world.store.delete(today - 10)
        XCTAssertEqual(world.store.currentCycle?.start, today - 9)
        world.store.saveMedication(MedicationItem(id: UUID(), name: "Pill"))
        world.store.setSituation(.conceiving, from: today)
        let shared = try TemporaryFiles.write(Data(), name: "shared")
        world.store.deleteEverything()
        XCTAssertEqual(world.store.makeBackup().entries, [])
        XCTAssertNil(world.store.currentCycle)
        XCTAssertNil(world.store.undo)
        XCTAssertEqual(world.store.situation, .tracking)
        XCTAssertTrue(world.store.medications.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: shared.path))
    }

    func testCyclesContainingADay() {
        world.logPeriods(startingDaysAgo: [38, 10])
        XCTAssertEqual(world.store.cycle(containing: today - 20)?.start, today - 38)
        XCTAssertNil(world.store.cycle(containing: today - 50))
        XCTAssertEqual(world.store.completedCycles.count, 1)
    }

    func testAPeriodStartingTodayIsExpectedToLast() {
        world.logPeriods(startingDaysAgo: [28])
        world.log(daysAgo: 0) { $0.flow = .medium }
        XCTAssertEqual(CycleSummary.ring(for: world.store)?.periodLength, 5)
        XCTAssertTrue(world.store.isPredictedPeriod(today + 4))
        XCTAssertFalse(world.store.isPredictedPeriod(today + 5))
        world.store.refreshToday(today + 9)
        XCTAssertEqual(CycleSummary.ring(for: world.store)?.periodLength, 1)
    }

    /// On the day a period was due the estimate used to jump to the cycle after it.
    func testTheLastDaysOfACycleBelongToIt() {
        world.logPeriods(startingDaysAgo: [56, 28])
        XCTAssertEqual(world.store.moment(on: today), .dueToday)
        XCTAssertEqual(world.store.phase(on: today), .luteal)
        world.store.refreshToday(today + 2)
        XCTAssertEqual(world.store.moment(on: today + 2), .anyDay)
        XCTAssertEqual(world.store.phase(on: today + 2), .luteal)
    }

    func testWhatADayIsAbout() {
        world.logPeriods(startingDaysAgo: [38, 10])
        func headline(_ offset: Int) -> String? {
            CycleSummary.headline(for: today + offset, in: world.store)?.text
        }
        XCTAssertEqual(headline(-10), "Period")
        XCTAssertEqual(headline(-4), "Follicular phase")
        XCTAssertEqual(headline(0), "Fertile days")
        XCTAssertEqual(headline(4), "Likely ovulation")
        XCTAssertEqual(headline(8), "Luteal phase")
        XCTAssertNil(headline(-60))
    }

    func testSharedServicesUseWhatTheyAreGiven() {
        func services() -> AppServices {
            AppServices(persistence: world.persistence, defaults: world.defaults, arguments: [])
        }
        XCTAssertFalse(services().lock.isLocked)
        XCTAssertFalse(services().settings.hasSeenOnboarding)
        world.defaults.set(true, forKey: AppSettings.Key.appLock)
        XCTAssertTrue(services().lock.isLocked)
        // Someone who comes from 1.0 has a log, and isn't asked the beginner's questions.
        world.log(daysAgo: 2) { $0.flow = .light }
        XCTAssertTrue(services().settings.hasSeenOnboarding)
    }
}
