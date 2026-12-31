//
//  PeriodPicker.swift
//  CycleOne
//

import SwiftUI

/// Marks many period days in one go, for catching up or fixing a mistake.
struct PeriodPicker: View {
    @EnvironmentObject private var store: CycleStore
    @Environment(\.dismiss) private var dismiss
    @State private var month: CalendarMonth
    /// Days changed here, and whether each is now a period day.
    @State private var changes: [CalendarDay: Bool]

    init(month: CalendarMonth) {
        _month = State(initialValue: month)
        _changes = State(initialValue: [:])
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(L10n["period_picker.help"])
                        .foregroundStyle(Palette.inkSoft)
                        .padding(.horizontal, 4)
                    MonthHeader(month: $month, last: CalendarMonth(containing: store.today))
                    MonthGrid(
                        month: month,
                        today: store.today,
                        selected: nil,
                        mark: { DayMark(isPeriod: isPeriod($0)) },
                        isEnabled: { $0 <= store.today },
                        onTap: toggle
                    )
                }
                .padding(16)
                .readableWidth()
            }
            .paperBackground()
            .navigationTitle(L10n["calendar.edit_period"])
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n["common.cancel"]) { dismiss() }
                        .accessibilityIdentifier("PeriodPicker_Cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n["common.save"], action: save)
                        .disabled(changes.isEmpty)
                        .accessibilityIdentifier("PeriodPicker_Save")
                }
            }
        }
        .interactiveDismissDisabled(!changes.isEmpty)
    }

    private func isPeriod(_ day: CalendarDay) -> Bool {
        changes[day] ?? store.entry(on: day).flow.isBleeding
    }

    private func toggle(_ day: CalendarDay) {
        changes[day] = !isPeriod(day)
    }

    private func save() {
        store.setPeriodDays(Set(changes.filter(\.value).keys), in: Array(changes.keys))
        dismiss()
    }
}
