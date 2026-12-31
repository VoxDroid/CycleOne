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
    /// The day of the cycle the dial points at, when it isn't today.
    @State private var lookedAt: Int?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    top
                    FlowToday()
                    if !store.medications.isEmpty {
                        MedicationChecklist(day: store.today)
                    }
                    expected
                    if let next = store.forecast.next {
                        UpcomingList(first: next, later: Array(store.forecast.upcoming.dropFirst()))
                    }
                    phase
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
                .readableWidth()
            }
            .paperBackground()
            .navigationTitle(store.today.longText)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $editedDay) { day in
                LogView(entry: store.entry(on: day))
            }
            .sheet(isPresented: $isPickingPeriod) {
                PeriodPicker(month: CalendarMonth(containing: store.today))
            }
        }
        .accessibilityIdentifier("TodayViewRoot")
    }

    @ViewBuilder
    private var top: some View {
        if let cycle = store.currentCycle, let ring = CycleSummary.ring(for: store) {
            CycleDial(store: store, cycle: cycle, ring: ring, lookedAt: $lookedAt)
                .frame(maxWidth: 360)
                .padding(.top, 12)
                .onChange(of: cycle.start) { lookedAt = nil }
            Button(L10n["today.log_more"]) { editedDay = store.today }
                .buttonStyle(FilledButtonStyle())
                .accessibilityIdentifier("Today_LogButton")
        } else {
            FirstPeriodPrompt(
                isReturning: store.currentCycle != nil,
                pickDays: { isPickingPeriod = true },
                logToday: { editedDay = store.today }
            )
        }
    }

    @ViewBuilder
    private var expected: some View {
        let symptoms = settings.showsPredictions
            ? PatternFinder.expected(
                on: store.today,
                entries: store.entries,
                cycles: store.cycles,
                nextStart: store.forecast.next?.periodStart
            )
            : []
        if !symptoms.isEmpty {
            Panel(L10n["today.around_now"]) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(symptoms.prefix(4)) { symptom in
                        HStack(alignment: .firstTextBaseline) {
                            Text(store.symptom(id: symptom.id).title)
                                .foregroundStyle(Palette.ink)
                            Spacer()
                            Text(L10n.format("today.expected_count", symptom.hits, symptom.cycles))
                                .font(.subheadline)
                                .foregroundStyle(Palette.inkSoft)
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
        if let phase = store.phase(on: store.today), settings.showsFertility || phase == .period {
            Panel(phase.title) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(phase.explanation)
                        .foregroundStyle(Palette.ink)
                    Text(L10n["common.estimate_note"])
                        .font(.footnote)
                        .foregroundStyle(Palette.inkSoft)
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
    let logToday: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                CycleRing(model: RingModel(length: 28, periodLength: 5), markedOffset: 0)
                    .opacity(0.45)
                Text(L10n[isReturning ? "today.empty_returning" : "today.empty_title"])
                    .font(.title2.bold())
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                    .padding(48)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: 320)
            .padding(.top, 12)

            Button(L10n["today.pick_days"], action: pickDays)
                .buttonStyle(FilledButtonStyle())
                .accessibilityIdentifier("Today_PickDays")
            Button(L10n["today.log_something_else"], action: logToday)
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier("Today_LogButton")
        }
    }
}

/// One tap to say how today's flow is.
struct FlowToday: View {
    @EnvironmentObject private var store: CycleStore

    var body: some View {
        Panel(L10n["today.flow"]) {
            FlowPicker(selection: Binding(
                get: { store.entry(on: store.today).flow },
                set: { flow in
                    var entry = store.entry(on: store.today)
                    entry.flow = flow
                    store.save(entry)
                }
            ))
            .padding(8)
        }
    }
}

struct MedicationChecklist: View {
    @EnvironmentObject private var store: CycleStore
    let day: CalendarDay

    var body: some View {
        Panel(L10n["section.medications"]) {
            ForEach(store.medications) { medication in
                if medication != store.medications.first {
                    RowDivider()
                }
                let isTaken = store.doses[day]?.contains(medication.id) ?? false
                Button {
                    store.toggleTaken(medication, on: day)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: isTaken ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundStyle(isTaken ? AnyShapeStyle(.tint) : AnyShapeStyle(Palette.inkSoft))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(medication.name)
                                .foregroundStyle(Palette.ink)
                            if !medication.detail.isEmpty {
                                Text(medication.detail)
                                    .font(.subheadline)
                                    .foregroundStyle(Palette.inkSoft)
                            }
                        }
                        Spacer()
                    }
                    .padding(16)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isTaken ? .isSelected : [])
                .accessibilityIdentifier("Medication_\(medication.name)")
            }
        }
    }
}

struct UpcomingList: View {
    @EnvironmentObject private var settings: AppSettings
    let first: PredictedCycle
    let later: [PredictedCycle]

    var body: some View {
        Panel(L10n["today.coming_up"]) {
            row(L10n["today.next_period"], first.startRange.text, color: Palette.period)
            if settings.showsFertility {
                RowDivider()
                row(L10n["today.fertile_window"], first.fertileWindow.text, color: Palette.fertile)
                    .accessibilityIdentifier("Today_FertileWindow")
                RowDivider()
                row(ovulationTitle, first.ovulation.shortText, color: Palette.fertile)
            }
            RowDivider()
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(later) { cycle in
                        HStack {
                            Text(cycle.periodStart.mediumText)
                                .foregroundStyle(Palette.ink)
                            Spacer()
                            Text(L10n.counted("today.give_or_take", cycle.spread))
                                .foregroundStyle(Palette.inkSoft)
                        }
                        .font(.subheadline)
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

    private var ovulationTitle: String {
        switch first.basis {
        case .calendar: L10n["today.ovulation"]
        case .ovulationTest: L10n["today.ovulation_from_test"]
        case .temperature: L10n["today.ovulation_from_temperature"]
        }
    }

    private func row(_ title: String, _ value: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle()
                .fill(color)
                .frame(width: 9, height: 9)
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
