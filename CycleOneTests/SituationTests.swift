//
//  SituationTests.swift
//  CycleOneTests
//

@testable import CycleOne
import XCTest

@MainActor
final class SituationTests: XCTestCase {
    private var world = TestWorld()
    private let today = TestWorld.today

    override func setUp() async throws {
        world = TestWorld()
    }

    func testAPregnancyStopsTheEstimates() throws {
        world.logPeriods(startingDaysAgo: [108, 80, 52])
        XCTAssertNil(world.store.pregnancy)
        world.store.setSituation(.pregnant, from: today - 52)
        XCTAssertEqual(world.store.situation, .pregnant)
        XCTAssertNil(world.store.forecast.next)
        XCTAssertNil(world.store.phase(on: today))
        XCTAssertNil(CycleSummary.ring(for: world.store))
        XCTAssertFalse(world.store.isWonderingAboutPeriod)
        XCTAssertEqual(world.store.statistics.usedLengths, [28, 28])
        XCTAssertEqual(world.snapshots.read()?.placeholder, "Pregnant")

        let progress = try XCTUnwrap(world.store.pregnancy)
        XCTAssertEqual([progress.weeks, progress.days], [7, 3])
        XCTAssertEqual(progress.dueDay, today - 52 + 280)
        XCTAssertEqual(progress.fraction, 52.0 / 280, accuracy: 0.001)
        XCTAssertEqual(PregnancyProgress(start: today, day: today + 300).fraction, 1)
        XCTAssertEqual(PregnancyProgress(start: today, day: today - 3).weeks, 0)
    }

    func testTheHiddenWidgetDoesNotSayPregnant() async {
        world.settings.hidesWidgetDetails = true
        world.store.setSituation(.pregnant, from: today)
        await world.settle()
        XCTAssertEqual(world.snapshots.read()?.placeholder, "CycleOne")
    }

    /// The months of a pregnancy used to be counted as one very long cycle.
    func testABreakStaysOutOfTheAverages() {
        world.logPeriods(startingDaysAgo: [456, 428, 400, 40, 12])
        world.store.setSituation(.pregnant, from: today - 400)
        world.store.setSituation(.postpartum, from: today - 120)
        world.store.setSituation(.tracking, from: today - 40)
        XCTAssertEqual(world.store.cycles.map(\.isPaused), [false, false, true, false, false])
        XCTAssertEqual(world.store.statistics.usedLengths, [28, 28, 28])
        XCTAssertNotNil(world.store.forecast.next)
        XCTAssertNil(world.store.ovulation(around: today - 390))
    }

    func testChangingItsMind() {
        world.store.setSituation(.pregnant, from: today - 20)
        world.store.setSituation(.conceiving, from: today - 30)
        XCTAssertEqual(world.store.stages.map(\.situation), [.conceiving])
        world.store.setSituation(.conceiving, from: today)
        XCTAssertEqual(world.store.stages.count, 1, "The same situation again adds nothing")
        world.store.setSituation(.tracking, from: today - 40)
        XCTAssertTrue(world.store.stages.isEmpty)
        // A scan moves the date of a pregnancy that is going on.
        world.store.setSituation(.pregnant, from: today - 60)
        world.store.setSituation(.pregnant, from: today - 50)
        XCTAssertEqual(world.store.stages.map(\.start), [today - 50])
        // A second pregnancy is a new one, with its own first day.
        world.store.setSituation(.postpartum, from: today - 30)
        world.store.setSituation(.pregnant, from: today - 10)
        XCTAssertEqual(world.store.stages.count, 3)
    }

    func testAMistakeLeavesNoTrace() {
        world.logPeriods(startingDaysAgo: [40, 12])
        let forecast = world.store.forecast
        world.store.setSituation(.pregnant, from: today - 12)
        XCTAssertNil(world.store.forecast.next)
        world.store.removeSituation()
        XCTAssertEqual(world.store.situation, .tracking)
        XCTAssertEqual(world.store.forecast, forecast)
    }

    /// People often say so a few days late. The new period used to be left without any estimate then.
    func testSayingLateThatAPeriodIsBack() {
        world.store.setSituation(.postpartum, from: today - 100)
        world.logPeriods(startingDaysAgo: [4])
        world.store.setSituation(.tracking, from: today)
        XCTAssertEqual(world.store.cycles.map(\.isPaused), [false])
        XCTAssertNotNil(world.store.forecast.next)
    }

    func testAPregnancyWithoutADateMakesNoneUp() {
        world.store.setSituation(.pregnant, from: today, isDateKnown: false)
        XCTAssertEqual(world.store.situation, .pregnant)
        XCTAssertNil(world.store.pregnancy)
        XCTAssertEqual(SituationView.suggestedStart(for: .pregnant, in: world.store), today)
        world.store.setSituation(.pregnant, from: today - 70)
        XCTAssertEqual(world.store.pregnancy?.weeks, 10)
        XCTAssertEqual(SituationView.suggestedStart(for: .pregnant, in: world.store), today - 70)
    }

    func testPerimenopauseWidensTheRange() {
        world.logPeriods(startingDaysAgo: [86, 58, 30, 2])
        XCTAssertEqual(world.store.statistics.spread, 3)
        world.store.setSituation(.perimenopause, from: today - 5)
        XCTAssertEqual(world.store.statistics.spread, 7)
        XCTAssertNotNil(world.store.forecast.next)
    }

    func testPausesAreRanges() {
        func stage(_ situation: LifeSituation, _ day: Int) -> LifeStageItem {
            LifeStageItem(situation: situation, start: CalendarDay(number: day))
        }
        let pauses = LifeStageItem.pauses(in: [
            stage(.conceiving, 1), stage(.pregnant, 10), stage(.pregnant, 10), stage(.tracking, 20), stage(
                .noPeriods,
                30
            ),
        ])
        XCTAssertEqual(pauses.map(\.lowerBound.number), [10, 30])
        XCTAssertEqual(pauses.first?.upperBound.number, 19)
    }

    func testTheSuggestedFirstDay() {
        func suggestion(_ situation: LifeSituation) -> CalendarDay {
            SituationView.suggestedStart(for: situation, in: world.store)
        }
        XCTAssertEqual(suggestion(.pregnant), today)
        world.logPeriods(startingDaysAgo: [3])
        XCTAssertEqual(suggestion(.pregnant), today - 3)
        XCTAssertEqual(suggestion(.tracking), today)
        world.store.setSituation(.postpartum, from: today - 100)
        XCTAssertEqual(suggestion(.tracking), today - 3, "The period that came back is where tracking starts again")
        XCTAssertEqual(suggestion(.noPeriods), today)
    }

    func testSomeoneOnThePillLearnsWhyNoFertileDaysShow() {
        XCTAssertEqual(SituationView.helpKey(for: .conceiving, method: .pill), "birth_control.hormonal_help")
        XCTAssertEqual(SituationView.helpKey(for: .conceiving, method: .copperIUD), "situation.start_help")
        XCTAssertEqual(SituationView.helpKey(for: .conceiving, method: nil), "situation.start_help")
        XCTAssertEqual(SituationView.helpKey(for: .pregnant, method: .pill), "situation.pause_help")
    }

    func testTheWelcomeAsksOnlyWhatMakesSense() {
        XCTAssertEqual(WelcomeView.steps(for: .tracking), WelcomeView.Step.allCases)
        XCTAssertEqual(WelcomeView.steps(for: .pregnant), [.hello, .situation, .lastPeriod])
        XCTAssertEqual(WelcomeView.steps(for: .postpartum), [.hello, .situation])
    }

    func testEverySituationHasWords() {
        for situation in LifeSituation.allCases {
            XCTAssertFalse(situation.title.hasPrefix("situation."))
            XCTAssertFalse(situation.about.hasPrefix("situation."))
        }
        XCTAssertEqual(Set(LifeSituation.allCases.map(\.id)).count, 6)
    }
}

@MainActor
final class BirthControlTests: XCTestCase {
    private var world = TestWorld()
    private let today = TestWorld.today

    override func setUp() async throws {
        world = TestWorld()
    }

    private func plan(_ method: BirthControlMethod, daysAgo: Int = 0) -> BirthControlPlan {
        BirthControlPlan(method: method, start: today - daysAgo)
    }

    private func steps(_ plan: BirthControlPlan, days: Int = 60) -> [Int: BirthControlPlan.Step] {
        (0 ..< days).reduce(into: [:]) { result, day in result[day + 1] = plan.step(on: plan.start + day) }
    }

    func testThePill() {
        var pill = plan(.pill)
        XCTAssertEqual(steps(pill).keys.sorted(), Array(1 ... 21) + Array(29 ... 49) + Array(57 ... 60))
        XCTAssertTrue(pill.isBreak(on: today + 21))
        XCTAssertEqual(pill.packDay(on: today + 28), 1)
        XCTAssertEqual(pill.packDay(on: today - 1), 28)
        XCTAssertNil(pill.step(on: today - 1))
        pill.rhythm = 28
        XCTAssertEqual(steps(pill).count, 60)
        XCTAssertFalse(pill.isBreak(on: today + 27))
    }

    func testPatchAndRing() {
        XCTAssertEqual(steps(plan(.patch), days: 29), [
            1: .newPatch, 8: .newPatch, 15: .newPatch, 22: .removePatch, 29: .newPatch,
        ])
        XCTAssertEqual(steps(plan(.ring), days: 29), [1: .insertRing, 22: .removeRing, 29: .insertRing])
        XCTAssertTrue(plan(.ring, daysAgo: 22).isBreak(on: today))
        XCTAssertFalse(plan(.implant, daysAgo: 22).isBreak(on: today))
    }

    /// Doctors count from the last injection, not from the first one.
    func testAnInjectionCountsFromTheLastOne() {
        let injection = plan(.injection, daysAgo: 100)
        XCTAssertEqual(injection.nextStep(from: today - 99)?.day, today - 16)
        // One that was missed stays due. It must not turn into "in twelve weeks".
        XCTAssertEqual(injection.nextStep(from: today)?.day, today)
        XCTAssertEqual(injection.step(on: today), .injection)
        XCTAssertNil(injection.step(on: today - 17))
        XCTAssertNil(injection.step(on: today - 101))
        let next = injection.nextStep(from: today, lastInjection: today - 10)
        XCTAssertEqual(next?.day, today + 74)
        XCTAssertEqual(next?.step, .injection)
        XCTAssertNil(injection.step(on: today, lastInjection: today))
    }

    func testDevicesOnlyHaveADayToReplaceThem() {
        var implant = plan(.implant, daysAgo: 500)
        XCTAssertNil(implant.nextStep(from: today))
        implant.replaceOn = today + 400
        XCTAssertEqual(implant.nextStep(from: today)?.day, today + 400)
        XCTAssertEqual(implant.nextStep(from: today + 401)?.day, today + 401)
        XCTAssertEqual(implant.step(on: today + 400), .replace)
        XCTAssertNil(implant.step(on: today))
    }

    func testHormonesHideTheFertileDays() {
        world.logPeriods(startingDaysAgo: [38, 10])
        XCTAssertTrue(world.store.isFertile(today))
        world.store.saveBirthControl(plan(.pill, daysAgo: 10))
        XCTAssertFalse(world.store.showsFertility)
        XCTAssertFalse(world.store.isFertile(today))
        world.store.saveBirthControl(plan(.copperIUD))
        XCTAssertTrue(world.store.isFertile(today))
        XCTAssertEqual(BirthControlMethod.allCases.filter { !$0.isHormonal }, [.copperIUD])
    }

    func testSwitchingAndStopping() {
        world.store.saveBirthControl(plan(.pill, daysAgo: 60))
        var ring = plan(.ring, daysAgo: 5)
        world.store.saveBirthControl(ring)
        XCTAssertEqual(world.store.birthControlHistory.map(\.end), [today - 6, nil])
        ring.isReminderOn = false
        world.store.saveBirthControl(ring)
        XCTAssertEqual(world.store.birthControlHistory.count, 2)
        XCTAssertEqual(world.store.birthControl?.isReminderOn, false)
        world.store.stopBirthControl()
        XCTAssertNil(world.store.birthControl)
        XCTAssertEqual(world.store.birthControlHistory.map(\.end), [today - 6, today])
        XCTAssertNil(world.store.birthControlStep(on: today))
        XCTAssertNil(world.store.lastInjection)
    }

    func testTickingOffAnInjection() {
        world.store.saveBirthControl(plan(.injection, daysAgo: 84))
        XCTAssertEqual(world.store.birthControlStep(on: today), .injection)
        world.store.change(today) { $0.birthControlDone = true }
        XCTAssertEqual(world.store.lastInjection, today)
        XCTAssertEqual(world.store.birthControlStep(on: today), .injection, "It stays, so it can be unticked")
        XCTAssertNil(world.store.birthControlStep(on: today + 1))
        world.store.saveBirthControl(plan(.pill))
        XCTAssertNil(world.store.lastInjection)
        XCTAssertEqual(world.store.birthControlStep(on: today), .takePill)
    }

    /// The pill and the injection are ticked off in the same place. Pills used to move the date of the injection.
    func testTicksFromThePillAreNoInjections() {
        world.store.saveBirthControl(plan(.pill, daysAgo: 60))
        for day in 5 ... 20 {
            world.log(daysAgo: day) { $0.birthControlDone = true }
        }
        world.store.saveBirthControl(plan(.injection, daysAgo: 15))
        XCTAssertNil(world.store.lastInjection)
        XCTAssertEqual(world.store.birthControl?.nextStep(from: today)?.day, today + 69)
        let injection = plan(.injection, daysAgo: 200)
        XCTAssertEqual(injection.lastInjection(ticked: [today - 199, today - 110, today - 100, today - 30]), today - 30)
    }

    func testAChangeThatWasForgottenStaysForAFewDays() {
        world.store.saveBirthControl(plan(.patch, daysAgo: 9))
        XCTAssertEqual(world.store.birthControlStep(on: today), .newPatch, "It was due two days ago")
        world.log(daysAgo: 1) { $0.birthControlDone = true }
        XCTAssertNil(world.store.birthControlStep(on: today))
        // The day someone entered as the first one needs no catching up.
        world.store.saveBirthControl(plan(.ring, daysAgo: 2))
        XCTAssertNil(world.store.birthControlStep(on: today))
        XCTAssertNil(plan(.pill, daysAgo: 2).recentStep(before: today))
    }

    func testADeviceIsReplacedOnce() {
        var implant = plan(.implant, daysAgo: 900)
        implant.replaceOn = today - 5
        world.store.saveBirthControl(implant)
        XCTAssertEqual(world.store.birthControlStep(on: today), .replace)
        world.log(daysAgo: 2) { $0.birthControlDone = true }
        XCTAssertNil(world.store.birthControlStep(on: today))
    }

    func testWhatIsWorthAskingPermissionFor() {
        world.settings.reminders.isDiscreet = true
        XCTAssertFalse(world.store.hasReminders)
        world.store.saveBirthControl(plan(.implant))
        XCTAssertFalse(world.store.hasReminders)
        world.store.saveBirthControl(plan(.pill))
        XCTAssertTrue(world.store.hasReminders)
    }

    func testTheWords() {
        let pill = plan(.pill, daysAgo: 11)
        XCTAssertEqual(BirthControlCard.position(of: pill, on: today), "Day 12 of 28 in this pack")
        XCTAssertEqual(BirthControlCard.position(of: plan(.ring), on: today), "Vaginal ring")
        XCTAssertEqual(
            BirthControlCard.outlook(for: plan(.ring, daysAgo: 1), from: today, lastInjection: nil),
            "Take the ring out, Jul 5"
        )
        XCTAssertEqual(
            BirthControlCard.outlook(for: plan(.implant), from: today, lastInjection: nil),
            "In use since Jun 15, 2026"
        )
        XCTAssertEqual(BirthControlMethod.pill.rhythms.map { BirthControlView.rhythmText($0, for: .pill) }, [
            "21 days on, 7 off", "24 days on, 4 off", "No break",
        ])
        XCTAssertEqual(BirthControlView.rhythmText(12, for: .injection), "Every 12 weeks")
        let keys = Set(BirthControlMethod.allCases.map { BirthControlView.startKey(for: $0) })
        XCTAssertEqual(keys.count, 5)
        for text in BirthControlMethod.allCases.map(\.title) + keys.map({ L10n[$0] }) {
            XCTAssertFalse(text.contains("method.") || text.contains("birth_control."), text)
        }
        let all: [BirthControlPlan.Step] = [
            .takePill, .newPatch, .removePatch, .insertRing, .removeRing, .injection, .replace,
        ]
        XCTAssertFalse(all.contains { $0.title.contains("birth_control.") })
    }
}
