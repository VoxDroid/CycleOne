//
//  CalendarView.swift
//  CycleOne
//

import SwiftUI

struct CalendarView: View {
    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings
    @State private var month = CalendarMonth(containing: .today)
    @State private var selected = CalendarDay.today
    @State private var editedDay: CalendarDay?
    @State private var isPickingPeriod = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    VStack(spacing: 10) {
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
                    CalendarLegend(showsPredictions: settings.showsPredictions, showsFertility: settings.showsFertility)
                    DaySummary(day: selected) { editedDay = selected }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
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
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(L10n["calendar.edit_period"], systemImage: "drop") { isPickingPeriod = true }
                        .accessibilityIdentifier("Calendar_EditPeriod")
                    NavigationLink {
                        YearView(year: month.year)
                    } label: {
                        Label(L10n["calendar.year"], systemImage: "square.grid.3x3")
                    }
                    .accessibilityIdentifier("Calendar_Year")
                }
            }
            .sheet(item: $editedDay) { day in
                LogView(entry: store.entry(on: day))
            }
            .sheet(isPresented: $isPickingPeriod) {
                PeriodPicker(month: min(month, CalendarMonth(containing: store.today)))
            }
        }
        .accessibilityIdentifier("CalendarViewRoot")
    }

    private func showToday() {
        withAnimation(.snappy) {
            month = CalendarMonth(containing: store.today)
            selected = store.today
        }
    }

    private func swipe(_ translation: CGSize) {
        guard abs(translation.width) > abs(translation.height) else { return }
        withAnimation(.snappy) { month = month.adding(translation.width < 0 ? 1 : -1) }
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
                item(L10n["calendar.predicted"]) { Capsule().fill(Palette.period.opacity(0.2)) }
                if showsFertility {
                    item(L10n["calendar.fertile"]) { Capsule().fill(Palette.fertile.opacity(0.24)) }
                    item(L10n["calendar.ovulation"]) {
                        Capsule().strokeBorder(Palette.fertileText, lineWidth: 2)
                    }
                }
            }
            if showsLogged {
                item(L10n["calendar.logged"]) {
                    Capsule().fill(Palette.inkSoft).frame(width: 8, height: 3)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .accessibilityIdentifier("CalendarLegend")
    }

    private func item(_ title: String, @ViewBuilder swatch: () -> some View) -> some View {
        HStack(spacing: 6) {
            swatch().frame(width: 18, height: 12)
            Text(title)
                .font(.caption)
                .foregroundStyle(Palette.inkSoft)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One thing logged on a day, in words.
struct DayFact: Equatable, Identifiable {
    let section: LogSection
    let value: String

    var id: LogSection {
        section
    }

    var label: String {
        section.title
    }

    /// For a line without room for labels: "Pain: 7 of 10, severe", but "Cramps" speaks for itself.
    var shortText: String {
        switch section {
        case .mood, .symptoms, .temperature, .notes: value
        default: label + ": " + value
        }
    }
}

/// What was logged on a day, in words.
struct DaySummary: View {
    @EnvironmentObject private var store: CycleStore
    let day: CalendarDay
    let onEdit: () -> Void

    var body: some View {
        let entry = store.entry(on: day)
        let facts = Self.facts(for: entry, in: store)
        Panel {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(day.longText)
                        .font(.headline)
                        .foregroundStyle(Palette.ink)
                    if let line = Self.position(of: day, in: store) {
                        Text(line)
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
                ForEach(facts) { fact in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(fact.label)
                            .font(.caption)
                            .foregroundStyle(Palette.inkSoft)
                        Text(fact.value)
                            .foregroundStyle(Palette.ink)
                    }
                    .accessibilityElement(children: .combine)
                }
                // A log says what happened, so there's nothing to log on a day that hasn't come.
                if day <= store.today {
                    Button(L10n[entry.isEmpty ? "calendar.log_day" : "calendar.edit_day"], action: onEdit)
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityIdentifier("Calendar_LogButton")
                }
            }
            .padding(16)
        }
    }

    /// "Day 12 · luteal phase", or what is expected on a day still to come.
    static func position(of day: CalendarDay, in store: CycleStore) -> String? {
        if store.isPredictedPeriod(day) {
            return L10n["calendar.predicted"]
        }
        guard let cycle = store.cycle(containing: day),
              day <= max(store.today, (store.forecast.next?.periodStart ?? store.today) - 1)
        else {
            return nil
        }
        let position = L10n.format("today.cycle_day", cycle.cycleDay(of: day))
        guard let phase = store.phase(on: day), store.settings.showsFertility || phase == .period else {
            return position
        }
        return position + " · " + phase.title.lowercased(with: L10n.locale)
    }

    static func facts(for entry: DayEntry, in store: CycleStore) -> [DayFact] {
        LogSection.allCases.compactMap { section in
            guard section.hasValue(in: entry) else { return nil }
            let value: String? = switch section {
            case .flow: entry.flow == .none ? nil : entry.flow.title
            case .pain: PainSlider.description(of: entry.pain)
            case .mood: entry.mood?.title
            case .energy: entry.energy?.title
            case .symptoms: store.symptoms(on: entry.day).map(\.title).formatted(.list(type: .and).locale(L10n.locale))
            case .temperature: entry.temperature.map(store.settings.temperatureUnit.text)
            case .cervicalFluid: entry.cervicalFluid?.title
            case .ovulationTest: entry.ovulationTest?.title
            case .intimacy: entry.intimacy?.title
            case .sleep: entry.sleepHours.map { L10n.hours($0) }
            case .notes: entry.notes
            }
            return value.map { DayFact(section: section, value: $0) }
        }
    }
}
