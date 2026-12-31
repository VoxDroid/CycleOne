//
//  CalendarView.swift
//  CycleOne
//

import SwiftUI

struct CalendarView: View {
    @EnvironmentObject private var store: CycleStore
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var month = CalendarMonth(containing: .today)
    @State private var selected = CalendarDay.today
    @State private var editedDay: CalendarDay?
    @State private var isPickingPeriod = false
    @State private var isShowingYear = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 8) {
                        MonthHeader(month: $month)
                        MonthGrid(
                            month: month,
                            today: store.today,
                            selected: selected,
                            mark: { DayMark(day: $0, store: store) },
                            isEnabled: { _ in true },
                            onTap: { selected = $0 }
                        )
                        .gesture(
                            DragGesture(minimumDistance: 30).onEnded { swipe($0.translation) }
                        )
                    }
                    CalendarLegend(
                        showsPredictions: store.forecast.next != nil,
                        showsFertility: store.showsFertility
                    )
                    DaySummary(day: selected) { editedDay = selected }
                    Button {
                        isPickingPeriod = true
                    } label: {
                        HStack(spacing: 10) {
                            HandIcon(name: "action.edit_period", size: 24, accent: Palette.period)
                            Text(L10n["calendar.edit_period"])
                        }
                    }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityIdentifier("Calendar_EditPeriod")
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .readableWidth()
            }
            .paperBackground()
            .navigationTitle(L10n["tab.calendar"])
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if month != CalendarMonth(containing: store.today) || selected != store.today {
                        Button(L10n["tab.today"], action: showToday)
                            .accessibilityIdentifier("Calendar_Today")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isShowingYear = true } label: {
                        HandIcon(name: "action.year", size: 24, accent: Palette.period)
                            .accessibilityHidden(true)
                    }
                    .accessibilityLabel(L10n["calendar.year"])
                    .accessibilityIdentifier("Calendar_Year")
                }
            }
            .navigationDestination(isPresented: $isShowingYear) {
                YearView(year: month.year) { picked in
                    month = picked
                    isShowingYear = false
                }
            }
            .sheet(item: $editedDay) { LogView(day: $0, in: store) }
            .sheet(isPresented: $isPickingPeriod) {
                PeriodPicker(month: min(month, CalendarMonth(containing: store.today)))
            }
        }
        // At midnight the calendar moves along, unless another day was picked.
        .onChange(of: store.today) { old, new in
            guard selected == old else { return }
            selected = new
            month = CalendarMonth(containing: new)
        }
        .accessibilityIdentifier("CalendarViewRoot")
    }

    private func showToday() {
        withAnimation(reducesMotion ? nil : .snappy) {
            month = CalendarMonth(containing: store.today)
            selected = store.today
        }
    }

    private func swipe(_ translation: CGSize) {
        guard abs(translation.width) > abs(translation.height) else { return }
        withAnimation(reducesMotion ? nil : .snappy) { month = month.adding(translation.width < 0 ? 1 : -1) }
    }
}

struct CalendarLegend: View {
    let showsPredictions: Bool
    let showsFertility: Bool
    var showsLogged = true

    var body: some View {
        WrapLayout(spacing: 14) {
            item(L10n["calendar.period"]) { Capsule().fill(Palette.period) }
            if showsPredictions {
                item(L10n["calendar.predicted"]) { PredictedShape(cornerRadius: 6) }
            }
            if showsFertility {
                item(L10n["calendar.fertile"]) { Capsule().fill(Palette.fertile.opacity(0.24)) }
                item(L10n["calendar.ovulation"]) {
                    Capsule().strokeBorder(Palette.fertileText, lineWidth: 2)
                }
            }
            if showsLogged {
                item(L10n["calendar.logged"]) {
                    HStack(spacing: 2) {
                        ForEach([Palette.mood, Palette.bodySigns, Palette.fertileText], id: \.self) { color in
                            Circle().fill(color).frame(width: 5, height: 5)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .accessibilityIdentifier("CalendarLegend")
    }

    private func item(_ title: String, @ViewBuilder swatch: () -> some View) -> some View {
        HStack(spacing: 6) {
            swatch().frame(width: 20, height: 13)
            Text(title)
                .font(.caption)
                .foregroundStyle(Palette.inkSoft)
        }
        .accessibilityElement(children: .combine)
    }
}
