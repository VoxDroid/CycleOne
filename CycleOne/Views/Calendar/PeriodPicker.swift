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
    @State private var hasFailed: Bool

    init(month: CalendarMonth) {
        _month = State(initialValue: month)
        _changes = State(initialValue: [:])
        _hasFailed = State(initialValue: false)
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
                        onTap: { changes = Self.toggled($0, in: changes, store: store) },
                        isPicker: true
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
        .saveFailedAlert($hasFailed, tryAgain: save)
    }

    private func isPeriod(_ day: CalendarDay) -> Bool {
        changes[day] ?? store.entry(on: day).flow.isBleeding
    }

    /// A tap on its own marks a whole period of the usual length, because that's what people do most.
    /// Next to days that are already marked, it adds or removes just the one.
    static func toggled(
        _ day: CalendarDay,
        in changes: [CalendarDay: Bool],
        store: CycleStore
    ) -> [CalendarDay: Bool] {
        func isMarked(_ day: CalendarDay) -> Bool {
            changes[day] ?? store.entry(on: day).flow.isBleeding
        }

        var result = changes
        let length = store.statistics.periodLength
        let isAlone = !isMarked(day) && !(-3 ... length).contains { isMarked(day + $0) }
        result[day] = !isMarked(day)
        // Days that were answered with "none" or "spotting" stay as they are.
        for next in (1 ..< max(isAlone ? length : 1, 1)).map({ day + $0 })
            where next <= store.today && store.entry(on: next).answeredFlow == nil
        {
            result[next] = true
        }
        return result
    }

    private func save() {
        if store.setPeriodDays(Set(changes.filter(\.value).keys), in: Array(changes.keys)) {
            dismiss()
        } else {
            store.trouble = nil
            hasFailed = true
        }
    }
}
