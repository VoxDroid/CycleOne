//
//  TodayView.swift
//  CycleOne
//

import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings
    @State private var editedDay: CalendarDay?
    @State private var isPickingPeriod = false
    @State private var isChoosingSituation = false
    /// The day of the cycle the dial points at, when it isn't today.
    @State private var lookedAt: Int?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 26) {
                    top
                    if store.isWonderingAboutPeriod {
                        PeriodQuestion(pickDays: { isPickingPeriod = true })
                    }
                    QuickLog(logMore: { editedDay = store.today })
                    if let plan = store.birthControl {
                        BirthControlCard(plan: plan, day: store.today)
                    }
                    if !store.medications.isEmpty {
                        MedicationChecklist(day: store.today)
                    }
                    expected
                    if store.forecast.next != nil {
                        UpcomingList()
                    }
                    phase
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
                .readableWidth()
            }
            .paperBackground()
            .navigationTitle(store.today.longText)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $editedDay) { LogView(day: $0, in: store) }
            .sheet(isPresented: $isPickingPeriod) {
                PeriodPicker(month: CalendarMonth(containing: store.today))
            }
            .sheet(isPresented: $isChoosingSituation) {
                NavigationStack { SituationView(isSheet: true) }
            }
        }
        .accessibilityIdentifier("TodayViewRoot")
    }

    @ViewBuilder
    private var top: some View {
        if let pregnancy = store.pregnancy {
            PregnancyCard(progress: pregnancy) { isChoosingSituation = true }
        } else if store.situation.pausesEstimates {
            PausedCard(situation: store.situation) { isChoosingSituation = true }
        } else if let cycle = store.currentCycle, let ring = CycleSummary.ring(for: store) {
            VStack(spacing: 14) {
                CycleDial(store: store, cycle: cycle, ring: ring, lookedAt: $lookedAt)
                    .frame(maxWidth: 340)
                if let lookedAt, cycle.start + lookedAt < store.today {
                    Button(L10n.format("today.open_day", (cycle.start + lookedAt).shortText)) {
                        editedDay = cycle.start + lookedAt
                    }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityIdentifier("Dial_OpenDay")
                }
                RingLegend(showsFertility: ring.fertileDays != nil)
                if settings.showsPredictions, store.statistics.usedLengths.isEmpty {
                    Text(L10n["today.first_guess"])
                        .font(.footnote)
                        .foregroundStyle(Palette.inkSoft)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("Today_FirstGuess")
                }
            }
            .padding(.top, 10)
            .onChange(of: cycle.start) { lookedAt = nil }
        } else {
            FirstPeriodPrompt(isReturning: store.currentCycle != nil) { isPickingPeriod = true }
        }
    }

    @ViewBuilder
    private var expected: some View {
        let symptoms = settings.showsPredictions && !store.situation.pausesEstimates
            ? PatternFinder.expected(
                on: store.today,
                entries: store.entries,
                cycles: store.cycles,
                nextStart: store.forecast.next?.periodStart
            )
            : []
        if !symptoms.isEmpty {
            Panel(L10n["today.around_now"]) {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(symptoms.prefix(4)) { expected in
                        let symptom = store.symptom(id: expected.id)
                        HStack(spacing: 12) {
                            HandIcon(name: symptom.icon, size: 24, accent: symptom.tint)
                            Text(symptom.title)
                                .foregroundStyle(Palette.ink)
                            Spacer(minLength: 8)
                            Text(L10n.format("today.expected_count", expected.hits, expected.cycles))
                                .font(.subheadline)
                                .foregroundStyle(Palette.inkSoft)
                                .multilineTextAlignment(.trailing)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(16)
            }
            .accessibilityIdentifier("Today_Expected")
        }
    }

    @ViewBuilder
    private var phase: some View {
        if let phase = store.phase(on: store.today), store.showsFertility || phase == .period {
            Panel(phase.title) {
                HStack(alignment: .top, spacing: 14) {
                    HandIcon(name: phase.icon, size: 30, accent: phase.tint)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(phase.explanation)
                            .foregroundStyle(Palette.ink)
                        Text(L10n["common.estimate_note"])
                            .font(.footnote)
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
                .padding(16)
            }
        }
    }
}

/// What someone sees before there's a cycle to show.
struct FirstPeriodPrompt: View {
    /// True when there are old cycles but nothing recent.
    let isReturning: Bool
    let pickDays: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                CycleRing(model: RingModel(length: 28, periodLength: 5), markedOffset: 0)
                    .opacity(0.5)
                Text(L10n[isReturning ? "today.empty_returning" : "today.empty_title"])
                    .font(.title2.bold())
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                    .padding(56)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: 320)
            .padding(.top, 12)

            Button(L10n["today.pick_days"], action: pickDays)
                .buttonStyle(FilledButtonStyle())
                .accessibilityIdentifier("Today_PickDays")
        }
    }
}

/// Asks whether a period goes on when today has no answer yet.
struct PeriodQuestion: View {
    @EnvironmentObject private var store: CycleStore
    let pickDays: () -> Void

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    HandIcon(name: "phase.period", size: 26, accent: Palette.period)
                    Text(L10n["today.still_bleeding"])
                        .font(.headline)
                        .foregroundStyle(Palette.ink)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { answers }
                    VStack(spacing: 10) { answers }
                }
            }
            .padding(16)
        }
        // Without this the name would take the place of the ones inside.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("Today_PeriodQuestion")
    }

    @ViewBuilder
    private var answers: some View {
        Button(L10n["today.still_yes"]) { store.continuePeriod() }
            .buttonStyle(QuietButtonStyle())
            .accessibilityIdentifier("Period_Continue")
        Button(L10n["today.still_no"], action: end)
            .buttonStyle(QuietButtonStyle())
            .accessibilityIdentifier("Period_End")
    }

    /// With days in between that nobody answered, only the user knows which one was the last.
    private func end() {
        let isGap = store.currentCycle.map { store.today - $0.periodEnd > 1 } ?? false
        store.endPeriod()
        if isGap { pickDays() }
    }
}

/// The next period, the fertile days, and the months after that.
struct UpcomingList: View {
    @EnvironmentObject private var store: CycleStore

    var body: some View {
        if let next = store.forecast.next {
            Panel(L10n[store.situation == .conceiving ? "today.coming_up_conceiving" : "today.coming_up"]) {
                let fertile = store.forecast.upcoming.first { $0.ovulation.window.upperBound >= store.today } ?? next
                if store.situation == .conceiving {
                    fertility(fertile)
                    period
                } else {
                    period
                    fertility(fertile)
                }
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(store.forecast.upcoming.dropFirst()) { cycle in
                            HStack {
                                Text(cycle.periodStart.mediumText)
                                    .foregroundStyle(Palette.ink)
                                Spacer()
                                Text(L10n.counted("today.give_or_take", cycle.spread))
                                    .foregroundStyle(Palette.inkSoft)
                            }
                            .font(.subheadline)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.top, 14)
                } label: {
                    Text(L10n["today.later_periods"])
                        .foregroundStyle(Palette.ink)
                }
                .padding(16)
                .accessibilityIdentifier("Today_LaterPeriods")
            }
        }
    }

    @ViewBuilder
    private var period: some View {
        let isLate = store.forecast.daysLate > 0
        row(
            isLate ? L10n.counted("today.late", store.forecast.daysLate) : L10n["today.next_period"],
            Self.periodText(store.forecast),
            icon: "phase.period",
            tint: Palette.period
        )
        RowDivider()
    }

    @ViewBuilder
    private func fertility(_ next: PredictedCycle) -> some View {
        if store.showsFertility {
            row(
                L10n["today.fertile_window"],
                next.ovulation.window.text,
                icon: "fluid.watery",
                tint: Palette.fertileText
            )
            .accessibilityIdentifier("Today_FertileWindow")
            RowDivider()
            row(
                Self.ovulationTitle(next.ovulation.basis),
                next.ovulation.day.shortText,
                icon: "phase.ovulation",
                tint: Palette.fertileText
            )
            RowDivider()
        }
    }

    /// The likely range, or the day it was expected once that has passed.
    static func periodText(_ forecast: CycleForecast) -> String {
        guard let next = forecast.next, let expected = forecast.expectedStart else { return "" }
        return forecast.daysLate > 0
            ? L10n.format("today.was_expected", expected.shortText)
            : next.startRange.text
    }

    static func ovulationTitle(_ basis: OvulationBasis) -> String {
        switch basis {
        case .calendar: L10n["today.ovulation"]
        case .ovulationTest: L10n["today.ovulation_from_test"]
        case .temperature: L10n["today.ovulation_from_temperature"]
        }
    }

    private func row(_ title: String, _ value: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 14) {
            HandIcon(name: icon, size: 24, accent: tint)
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text(title)
                    Spacer(minLength: 12)
                    Text(value).fontWeight(.semibold)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(value).fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(Palette.ink)
        }
        .padding(16)
        .accessibilityElement(children: .combine)
    }
}
