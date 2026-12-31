//
//  SituationView.swift
//  CycleOne
//

import SwiftUI

/// What someone uses the app for right now, and since when.
struct SituationView: View {
    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    /// On its own page in Settings it saves right away and stays open.
    let isSheet: Bool
    @State private var picked: LifeSituation?
    @State private var start: CalendarDay?

    init(isSheet: Bool) {
        self.isSheet = isSheet
        _picked = State(initialValue: nil)
        _start = State(initialValue: nil)
    }

    private var situation: LifeSituation {
        picked ?? store.situation
    }

    var body: some View {
        Form {
            Group {
                Section {
                    ForEach(LifeSituation.allCases) { option in
                        Button { pick(option) } label: { SituationRow(situation: option, isOn: option == situation) }
                            .accessibilityAddTraits(option == situation ? .isSelected : [])
                            .accessibilityIdentifier("Situation_\(option.rawValue)")
                    }
                }
                if let picked {
                    Section {
                        DayPicker(
                            title: L10n[picked == .pregnant ? "situation.last_period" : "situation.since"],
                            day: Binding(get: { start ?? suggestedStart(for: picked) }, set: { start = $0 }),
                            range: store.today - 730 ... store.today
                        )
                        .accessibilityIdentifier("Situation_Start")
                        if picked == .pregnant {
                            DayPicker(
                                title: L10n["pregnancy.due_date"],
                                day: Binding(
                                    get: { (start ?? suggestedStart(for: picked)) + PregnancyProgress.length },
                                    set: { start = min($0 - PregnancyProgress.length, store.today) }
                                ),
                                range: store.today - 60 ... store.today + PregnancyProgress.length
                            )
                            .accessibilityIdentifier("Situation_Due")
                        }
                        Button(L10n["common.save"]) { save(picked) }
                            .fontWeight(.semibold)
                            .accessibilityIdentifier("Situation_Save")
                    } footer: {
                        FooterText(L10n[Self.helpKey(for: picked, method: store.birthControl?.method)])
                    }
                }
                if store.situation != .tracking {
                    Section {
                        Button(L10n.format("situation.remove", store.situation.title), role: .destructive) {
                            store.removeSituation()
                            close()
                        }
                        .foregroundStyle(Palette.danger)
                        .accessibilityIdentifier("Situation_Remove")
                    } footer: {
                        FooterText(L10n["situation.remove_help"])
                    }
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("settings.situation")
        .toolbar {
            if isSheet {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n["common.cancel"]) { dismiss() }
                        .accessibilityIdentifier("Situation_Cancel")
                }
            }
        }
    }

    static func helpKey(for situation: LifeSituation, method: BirthControlMethod?) -> String {
        if situation == .conceiving, method?.isHormonal == true { return "birth_control.hormonal_help" }
        return situation.pausesEstimates ? "situation.pause_help" : "situation.start_help"
    }

    private func pick(_ option: LifeSituation) {
        // Pressing "Pregnant" during a pregnancy opens its dates, because a scan often moves them.
        picked = option == store.situation && option != .pregnant ? nil : option
        start = nil
    }

    /// A pregnancy counts from the last period, and tracking again from the first one after a pause.
    private func suggestedStart(for situation: LifeSituation) -> CalendarDay {
        Self.suggestedStart(for: situation, in: store)
    }

    static func suggestedStart(for situation: LifeSituation, in store: CycleStore) -> CalendarDay {
        let lastPeriod = store.currentCycle?.start
        let pause = store.situation.pausesEstimates ? store.stages.last { $0.start <= store.today }?.start : nil
        if situation == .pregnant {
            return store.pregnancy?.start ?? lastPeriod ?? store.today
        }
        if let lastPeriod, let pause, !situation.pausesEstimates, lastPeriod > pause {
            return lastPeriod
        }
        return store.today
    }

    private func save(_ situation: LifeSituation) {
        store.setSituation(situation, from: start ?? suggestedStart(for: situation))
        // The signs of ovulation are what makes the estimate better, so they're put within reach.
        if situation == .conceiving {
            settings.showsFertility = true
            settings.visibleSections.formUnion(LogSection.fertilitySigns)
        }
        close()
    }

    private func close() {
        picked = nil
        if isSheet { dismiss() }
    }
}

struct SituationRow: View {
    let situation: LifeSituation
    let isOn: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            HandIcon(name: situation.icon, size: 30, accent: situation.tint)
            VStack(alignment: .leading, spacing: 3) {
                Text(situation.title)
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.ink)
                Text(situation.about)
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkSoft)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "checkmark")
                .fontWeight(.semibold)
                .foregroundStyle(Palette.ink)
                .opacity(isOn ? 1 : 0)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
    }
}

/// Picks a calendar day, without a time or a time zone to go wrong.
struct DayPicker: View {
    let title: String
    @Binding var day: CalendarDay
    let range: ClosedRange<CalendarDay>

    var body: some View {
        DatePicker(
            title,
            selection: Binding(get: { day.date() }, set: { day = CalendarDay($0) }),
            in: range.lowerBound.date() ... range.upperBound.date(),
            displayedComponents: .date
        )
        .environment(\.locale, L10n.locale)
        .environment(\.calendar, Calendar(identifier: .gregorian))
    }
}
