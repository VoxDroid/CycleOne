//
//  QuickLog.swift
//  CycleOne
//

import SwiftUI

/// The two things most people log every day, with everything else one press away.
struct QuickLog: View {
    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings
    let logMore: () -> Void

    var body: some View {
        let others = LoggedItem.items(for: store.entry(on: store.today), in: store)
            .filter { $0.section != .flow && ($0.section != .mood || !settings.visibleSections.contains(.mood)) }
        VStack(spacing: 14) {
            Panel(L10n["today.flow"]) {
                FlowPicker(selection: binding(\.answeredFlow))
                    .padding(12)
            }
            if settings.visibleSections.contains(.mood) {
                Panel(L10n["today.mood"]) {
                    ChoiceTiles(
                        values: Mood.allCases,
                        selection: binding(\.mood),
                        title: \.title,
                        identifier: { "Mood_\($0.key)" },
                        isOneRow: true
                    )
                    .padding(12)
                }
            }
            if !others.isEmpty {
                Panel(L10n["today.also_logged"]) {
                    WrapLayout(spacing: 8) {
                        ForEach(others) { LoggedPill(icon: $0.icon, text: $0.text, tint: $0.tint) }
                    }
                    .padding(12)
                }
                .accessibilityIdentifier("Today_AlsoLogged")
            }
            Button(L10n["today.log_more"], action: logMore)
                .buttonStyle(FilledButtonStyle())
                .accessibilityIdentifier("Today_LogButton")
        }
    }

    private func binding<Value>(_ field: WritableKeyPath<DayEntry, Value>) -> Binding<Value> {
        Binding(
            get: { store.entry(on: store.today)[keyPath: field] },
            set: { value in store.change(store.today) { $0[keyPath: field] = value } }
        )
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
                CheckRow(
                    title: medication.name,
                    detail: medication.detail,
                    icon: "log.pill",
                    isOn: store.doses[day]?.contains(medication.id) ?? false
                ) {
                    store.toggleTaken(medication, on: day)
                }
                .accessibilityIdentifier("Medication_\(medication.name)")
            }
        }
    }
}

/// A row that can be ticked off.
struct CheckRow: View {
    let title: String
    let detail: String
    let icon: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                HandIcon(name: icon, size: 26, accent: Palette.mind)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .foregroundStyle(Palette.ink)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isOn ? Palette.digestion : Palette.inkSoft)
            }
            .padding(16)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .sensoryFeedback(.success, trigger: isOn) { _, new in new }
    }
}
