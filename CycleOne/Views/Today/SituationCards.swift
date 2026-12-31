//
//  SituationCards.swift
//  CycleOne
//

import SwiftUI

/// Takes the place of the ring during a pregnancy.
struct PregnancyCard: View {
    let progress: PregnancyProgress
    let change: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .stroke(Palette.sunken, lineWidth: 14)
                Circle()
                    .trim(from: 0, to: max(progress.fraction, 0.005))
                    .stroke(Palette.fertile, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 4) {
                    HandIcon(name: "mode.pregnant", size: 40, accent: Palette.fertileText)
                    Text(L10n.counted("pregnancy.weeks", progress.weeks))
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .foregroundStyle(Palette.ink)
                    if progress.days > 0 {
                        Text(L10n.counted("pregnancy.extra_days", progress.days))
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
                .padding(40)
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 280)
            .padding(12)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("Today_Pregnancy")

            VStack(spacing: 6) {
                Text(L10n.format("pregnancy.due", progress.dueDay.mediumText))
                    .font(.headline)
                    .foregroundStyle(Palette.ink)
                Text(L10n["pregnancy.note"])
                    .font(.footnote)
                    .foregroundStyle(Palette.inkSoft)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            Button(L10n["pregnancy.change"], action: change)
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier("Today_ChangeSituation")
        }
        .padding(.top, 10)
    }
}

/// Takes the place of the ring when no periods are expected.
struct PausedCard: View {
    let situation: LifeSituation
    let change: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            HandIcon(name: situation.icon, size: 72, accent: situation.tint)
            Text(situation.title)
                .font(.title2.bold())
                .foregroundStyle(Palette.ink)
            Text(situation.about)
                .foregroundStyle(Palette.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Button(L10n[situation == .pregnant ? "pregnancy.add_date" : "situation.resume"], action: change)
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier("Today_ChangeSituation")
        }
        .multilineTextAlignment(.center)
        .padding(.top, 24)
        // Without this the name would take the place of the ones inside.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("Today_Paused")
    }
}

/// Where someone is with their method today, and what comes next.
struct BirthControlCard: View {
    @EnvironmentObject private var store: CycleStore
    let plan: BirthControlPlan
    let day: CalendarDay

    var body: some View {
        Panel(L10n["section.birth_control"]) {
            if let step = store.birthControlStep(on: day) {
                CheckRow(
                    title: step.title,
                    detail: Self.position(of: plan, on: day),
                    icon: plan.method.icon,
                    isOn: store.entry(on: day).birthControlDone
                ) {
                    store.change(day) { $0.birthControlDone.toggle() }
                }
                .accessibilityIdentifier("BirthControl_Done")
            } else {
                HStack(spacing: 14) {
                    HandIcon(name: plan.method.icon, size: 26, accent: plan.method.tint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.method.title)
                            .foregroundStyle(Palette.ink)
                        Text(Self.outlook(for: plan, from: day, lastInjection: store.lastInjection))
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
                .padding(16)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("BirthControl_Outlook")
            }
        }
    }

    /// "Day 12 of 28" for a pill pack, nothing for the rest.
    static func position(of plan: BirthControlPlan, on day: CalendarDay) -> String {
        plan.method == .pill
            ? L10n.format("birth_control.pack_day", plan.packDay(on: day), BirthControlPlan.packLength)
            : plan.method.title
    }

    static func outlook(for plan: BirthControlPlan, from day: CalendarDay, lastInjection: CalendarDay?) -> String {
        guard let next = plan.nextStep(from: day, lastInjection: lastInjection) else {
            return L10n.format("birth_control.since", plan.start.mediumText)
        }
        return L10n.format("birth_control.next", next.step.title, next.day.shortText)
    }
}
