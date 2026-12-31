//
//  YearView.swift
//  CycleOne
//

import SwiftUI

/// Twelve small months, to see the rhythm of a whole year.
struct YearView: View {
    @EnvironmentObject private var store: CycleStore
    @State private var year: Int
    let open: (CalendarMonth) -> Void

    init(year: Int, open: @escaping (CalendarMonth) -> Void) {
        _year = State(initialValue: year)
        self.open = open
    }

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
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 16)], spacing: 22) {
                    ForEach(1 ... 12, id: \.self) { month in
                        let shown = CalendarMonth(year: year, month: month)
                        Button { open(shown) } label: { SmallMonth(month: shown, store: store) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("Year_Month\(month)")
                    }
                }
                CalendarLegend(
                    showsPredictions: store.forecast.next != nil,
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
                        if store.entry(on: day).flow.isBleeding {
                            context.fill(Path(ellipseIn: dot), with: .color(Palette.period))
                        } else if store.isPredictedPeriod(day) {
                            let line = dot.insetBy(dx: 0.75, dy: 0.75)
                            context.stroke(Path(ellipseIn: line), with: .color(Palette.period), lineWidth: 1.5)
                        } else {
                            context.fill(Path(ellipseIn: dot), with: .color(Palette.hairline))
                        }
                        if day == store.today {
                            let ring = dot.insetBy(dx: -1.5, dy: -1.5)
                            context.stroke(Path(ellipseIn: ring), with: .color(Palette.ink), lineWidth: 1.5)
                        }
                    }
                }
            }
            .aspectRatio(7 / 6, contentMode: .fit)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
    }

    var spokenText: String {
        let count = month.days.filter { store.entry(on: $0).flow.isBleeding }.count
        let likely = month.days.first(where: store.isPredictedPeriod)
        return [
            month.title,
            count == 0 ? L10n["calendar.no_period_days"] : L10n.counted("calendar.period_days", count),
            likely.map { L10n.labeled(L10n["calendar.predicted"], $0.shortText) } ?? "",
        ].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
