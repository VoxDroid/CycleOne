//
//  CycleStore+Reading.swift
//  CycleOne
//

import Foundation

/// What the screens ask the store.
extension CycleStore {
    var currentCycle: CycleSpan? {
        cycles.last { $0.start <= today }
    }

    var completedCycles: [CycleSpan] {
        cycles.filter { $0.nextStart != nil }
    }

    var currentStage: LifeStageItem? {
        stages.last { $0.start <= today }
    }

    var situation: LifeSituation {
        currentStage?.situation ?? .tracking
    }

    /// The pregnancy that is going on, once there's a date to count from.
    var pregnancy: PregnancyProgress? {
        guard let stage = currentStage, stage.situation == .pregnant, stage.isDateKnown else { return nil }
        return PregnancyProgress(start: stage.start, day: today)
    }

    var birthControl: BirthControlPlan? {
        birthControlHistory.last { $0.end == nil }
    }

    /// The day an injection was last ticked off with the current plan.
    var lastInjection: CalendarDay? {
        guard let plan = birthControl, plan.method == .injection else { return nil }
        return plan.lastInjection(ticked: entries.values.filter { $0.birthControlDone && $0.day <= today }.map(\.day))
    }

    /// What there is to do on a day, including what should have been done shortly before and wasn't.
    func birthControlStep(on day: CalendarDay) -> BirthControlPlan.Step? {
        guard let plan = birthControl else { return nil }
        func isTicked(_ days: Range<CalendarDay>) -> Bool {
            entries.values.contains { $0.birthControlDone && days.contains($0.day) }
        }
        // An injection that was just ticked off stays, although it moves the next date.
        if plan.method == .injection, entry(on: day).birthControlDone {
            return .injection
        }
        if let replaceOn = plan.replaceOn, day > replaceOn, isTicked(replaceOn ..< day) {
            return nil
        }
        if let step = plan.step(on: day, lastInjection: lastInjection) {
            return step
        }
        return plan.recentStep(before: day).flatMap { isTicked($0.day ..< day) ? nil : $0.step }
    }

    /// Fertile days are off when the user hides them, and when hormones make a calendar estimate meaningless.
    var showsFertility: Bool {
        settings.showsFertility && birthControl?.method.isHormonal != true
    }

    func entry(on day: CalendarDay) -> DayEntry {
        entries[day] ?? DayEntry(day: day)
    }

    func symptom(id: String) -> SymptomType {
        knownTypes[id] ?? SymptomType(id: id, name: id, category: .other, isCustom: true)
    }

    func symptoms(of entry: DayEntry) -> [SymptomType] {
        entry.symptoms.map(symptom).sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }

    /// Removed medications count too, since they were taken then.
    func medicationsTaken(on day: CalendarDay) -> [MedicationItem] {
        allMedications.filter { doses[day]?.contains($0.id) ?? false }
    }

    func cycle(containing day: CalendarDay) -> CycleSpan? {
        cycles.last { $0.contains(day) }
    }

    func periodEnd(of cycle: CycleSpan) -> CalendarDay {
        CycleEngine.expectedPeriodEnd(of: cycle, today: today, usualLength: statistics.periodLength)
    }

    func moment(on day: CalendarDay) -> CycleMoment {
        guard let cycle = cycle(containing: day), cycle.nextStart == nil, !cycle.isPaused else { return .unknown }
        return CycleEngine.moment(on: day, cycle: cycle, periodEnd: periodEnd(of: cycle), forecast: forecast)
    }

    /// The ovulation estimate for the cycle a day is in.
    func ovulation(around day: CalendarDay) -> OvulationEstimate? {
        guard settings.showsPredictions, let cycle = cycle(containing: day) else { return nil }
        if cycle.nextStart != nil {
            return pastOvulations[cycle.start]
        }
        return forecast.upcoming.first { day <= $0.periodStart }?.ovulation ?? forecast.next?.ovulation
    }

    func phase(on day: CalendarDay) -> CyclePhase? {
        guard settings.showsPredictions, let cycle = cycle(containing: day), !cycle.isPaused else { return nil }
        let last = cycle.nextStart.map { $0 - 1 } ?? forecast.expectedUntil
        return last.flatMap {
            CycleEngine.phase(
                on: day,
                periodEnd: periodEnd(of: cycle),
                ovulation: ovulation(around: day),
                lastDay: $0
            )
        }
    }

    func isPredictedPeriod(_ day: CalendarDay) -> Bool {
        guard day >= today, !entry(on: day).flow.isBleeding, !entry(on: day).saidNoFlow else { return false }
        if let cycle = currentCycle, day <= periodEnd(of: cycle), day > cycle.periodEnd, forecast.next != nil {
            return true
        }
        return forecast.upcoming.contains { $0.period.contains(day) }
    }

    func isFertile(_ day: CalendarDay) -> Bool {
        showsFertility && estimates(near: day).contains { $0.window.contains(day) }
    }

    func isOvulation(_ day: CalendarDay) -> Bool {
        showsFertility && estimates(near: day).contains { $0.day == day }
    }

    private func estimates(near day: CalendarDay) -> [OvulationEstimate] {
        guard settings.showsPredictions else { return [] }
        if let cycle = cycle(containing: day), cycle.nextStart != nil {
            return pastOvulations[cycle.start].map { [$0] } ?? []
        }
        return forecast.upcoming.map(\.ovulation)
    }

    /// A period has started and today has no answer yet, so it's worth asking whether it goes on.
    var isWonderingAboutPeriod: Bool {
        guard let cycle = currentCycle, !cycle.isPeriodOver, !cycle.isPaused else { return false }
        // With fewer days than usual, some were probably never logged, so it's still worth asking later on.
        let isShort = cycle.periodLength < statistics.periodLength
        let latest = isShort ? CycleEngine.longestPeriod : CycleEngine.longestGapInsidePeriod + 1
        return entry(on: today).answeredFlow == nil
            && (1 ... latest).contains(today - cycle.periodEnd)
            && cycle.cycleDay(of: today) <= CycleEngine.longestPeriod
    }
}
