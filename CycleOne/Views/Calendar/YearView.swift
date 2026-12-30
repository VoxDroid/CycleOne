//
//  YearView.swift
//  CycleOne
//

import SwiftUI

/// Twelve small months, to see the rhythm of a whole year.
struct YearView: View {
    @EnvironmentObject private var store: CycleStore
    @State var year: Int

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                HStack {
                    arrow("chevron.left", L10n["calendar.previous_year"], id: "Year_Previous") { year -= 1 }
                    Spacer()
                    Text(String(year))
                        .font(.title2.bold())
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                        .accessibilityIdentifier("Year_Title")
                    Spacer()
                    arrow("chevron.right", L10n["calendar.next_year"], id: "Year_Next") { year += 1 }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 18)], spacing: 22) {
                    ForEach(1 ... 12, id: \.self) { month in
                        SmallMonth(month: CalendarMonth(year: year, month: month), store: store)
                    }
                }
                CalendarLegend(
                    showsPredictions: store.settings.showsPredictions,
                    showsFertility: false,
                    showsLogged: false
                )
            }
            .padding(20)
            .readableWidth()
        }
        .paperBackground()
        .navigationTitle(L10n["calendar.year"])
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("YearViewRoot")
    }

    private func arrow(_ icon: String, _ label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

struct SmallMonth: View {
    let month: CalendarMonth
    let store: CycleStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(month.shortName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.ink)
            Canvas { context, size in
                let side = size.width / 7
                let weeks = month.weeks(firstWeekday: MonthGrid.firstWeekday)
                for (row, week) in weeks.enumerated() {
                    for (column, day) in week.enumerated() {
                        guard let day else { continue }
                        let dot = CGRect(
                            x: CGFloat(column) * side + side * 0.14,
                            y: CGFloat(row) * side + side * 0.14,
                            width: side * 0.72,
                            height: side * 0.72
                        )
                        context.fill(Path(ellipseIn: dot), with: .color(color(for: day)))
                    }
                }
            }
            .aspectRatio(7 / 6, contentMode: .fit)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
    }

    private func color(for day: CalendarDay) -> Color {
        if store.entry(on: day).flow.isBleeding {
            return Palette.period
        }
        return store.isPredictedPeriod(day) ? Palette.period.opacity(0.3) : Palette.hairline
    }

    var spokenText: String {
        let count = month.days.filter { store.entry(on: $0).flow.isBleeding }.count
        return month.title + ", " + L10n.counted("calendar.period_days", count)
    }
}
