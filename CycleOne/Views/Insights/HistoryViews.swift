//
//  HistoryViews.swift
//  CycleOne
//

import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var store: CycleStore

    var body: some View {
        let longest = store.cycles.map { CycleRibbon.shownDays(of: $0, today: store.today) }.max() ?? 1
        List {
            if store.cycles.isEmpty {
                ContentUnavailableView(
                    L10n["history.empty_title"],
                    systemImage: "clock",
                    description: Text(L10n["history.empty_message"])
                )
                .listRowBackground(Color.clear)
            }
            ForEach(store.cycles.reversed()) { cycle in
                NavigationLink {
                    CycleDetailView(start: cycle.start)
                } label: {
                    CycleRow(cycle: cycle, longest: longest)
                }
                .accessibilityIdentifier("History_\(cycle.start.isoString)")
            }
            .listRowBackground(Palette.surface)
        }
        .scrollContentBackground(.hidden)
        .paperBackground()
        .navigationTitle(L10n["history.title"])
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("HistoryViewRoot")
    }
}

struct CycleRow: View {
    @EnvironmentObject private var store: CycleStore
    let cycle: CycleSpan
    let longest: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(cycle.start.mediumText)
                    .font(.headline)
                Spacer()
                Text(cycle.length.map { L10n.days($0) } ?? L10n["history.current"])
                    .foregroundStyle(Palette.inkSoft)
            }
            CycleRibbon(cycle: cycle, longest: longest)
            if !cycle.counts {
                Text(L10n[cycle.isPaused ? "history.paused" : "history.left_out"])
                    .font(.footnote)
                    .foregroundStyle(Palette.inkSoft)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spokenText(for: cycle, in: store))
    }

    static func spokenText(for cycle: CycleSpan, in store: CycleStore) -> String {
        var parts = [
            cycle.start.mediumText,
            cycle.length.map { L10n.days($0) } ?? L10n["history.current"],
            L10n.labeled(L10n["report.period"], L10n.days(cycle.periodLength)),
        ]
        if !cycle.counts {
            parts.append(L10n[cycle.isPaused ? "history.paused" : "history.left_out"])
        }
        return parts.joined(separator: ", ")
    }
}

struct CycleDetailView: View {
    @EnvironmentObject private var store: CycleStore
    @Environment(\.dismiss) private var dismiss
    let start: CalendarDay
    @State private var editedDay: CalendarDay?
    @State private var isAddingPeriod: Bool

    init(start: CalendarDay) {
        self.start = start
        _editedDay = State(initialValue: nil)
        _isAddingPeriod = State(initialValue: false)
    }

    /// Editing a day can move the start a little. It's still the cycle this page was opened for.
    private var cycle: CycleSpan? {
        store.cycles.first { abs($0.start - start) <= 3 }
    }

    var body: some View {
        List {
            if let cycle {
                Section {
                    CycleRibbon(cycle: cycle, longest: CycleRibbon.shownDays(of: cycle, today: store.today))
                        .padding(.vertical, 6)
                    fact(L10n["report.cycle"], cycle.length.map { L10n.days($0) } ?? L10n["history.current"])
                    fact(L10n["report.period"], L10n.days(cycle.periodLength))
                    if store.showsFertility, let ovulation = store.ovulation(around: cycle.start) {
                        fact(UpcomingList.ovulationTitle(ovulation.basis), ovulation.day.shortText)
                    }
                    if !cycle.bleedingBetweenPeriods.isEmpty {
                        fact(
                            L10n["history.between_periods"],
                            cycle.bleedingBetweenPeriods.map(\.shortText).joined(separator: ", ")
                        )
                    }
                }
                .listRowBackground(Palette.surface)

                if let usual = Self.suspectedGap(cycle, in: store) {
                    Section {
                        Text(L10n.format("history.maybe_missed", usual))
                            .foregroundStyle(Palette.ink)
                        Button(L10n["history.add_missed"]) { isAddingPeriod = true }
                            .accessibilityIdentifier("Cycle_AddMissed")
                        Button(L10n["history.really_long"]) { store.confirmLength(of: cycle) }
                            .accessibilityIdentifier("Cycle_ReallyLong")
                    }
                    .listRowBackground(Palette.surface)
                }

                Section {
                    Toggle(L10n["history.leave_out"], isOn: Binding(
                        get: { cycle.isExcluded },
                        set: { store.setExcluded($0, cycle: cycle) }
                    ))
                    .accessibilityIdentifier("Cycle_Exclude")
                } footer: {
                    FooterText(L10n["history.leave_out_help"])
                }
                .listRowBackground(Palette.surface)

                Section {
                    Button(L10n["history.not_a_period"]) { makeSpotting(cycle) }
                        .accessibilityIdentifier("Cycle_NotAPeriod")
                } footer: {
                    FooterText(L10n["history.not_a_period_help"])
                }
                .listRowBackground(Palette.surface)

                Section {
                    ForEach(days(in: cycle)) { entry in
                        Button { editedDay = entry.day } label: {
                            EntryRow(entry: entry, cycleDay: cycle.cycleDay(of: entry.day))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("Entry_\(entry.day.isoString)")
                    }
                } header: {
                    HeaderText(L10n["history.days"])
                }
                .listRowBackground(Palette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .paperBackground()
        .navigationTitle(start.mediumText)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editedDay) { LogView(day: $0, in: store) }
        .sheet(isPresented: $isAddingPeriod) {
            PeriodPicker(month: CalendarMonth(containing: start + store.statistics.cycleLength))
        }
        .accessibilityIdentifier("CycleDetailRoot")
    }

    /// The usual length, when this cycle is so long that a period in it probably wasn't logged.
    static func suspectedGap(_ cycle: CycleSpan, in store: CycleStore) -> Int? {
        guard let length = cycle.length, cycle.counts, store.statistics.skippedLengths.contains(length) else {
            return nil
        }
        return store.statistics.cycleLength
    }

    /// Spotting never starts a cycle, so the one before this runs on. The bar with "Undo" takes it back.
    private func makeSpotting(_ cycle: CycleSpan) {
        let days = (0 ..< cycle.periodLength).map { store.entry(on: cycle.start + $0) }.filter(\.flow.isBleeding)
        let isSaved = store.write(days.map { day in
            var changed = day
            changed.answeredFlow = .spotting
            return changed
        })
        if isSaved { dismiss() }
    }

    private func days(in cycle: CycleSpan) -> [DayEntry] {
        store.entries.values.filter { cycle.contains($0.day) }.sorted { $0.day < $1.day }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        ValueRow(label, value: value)
    }
}

/// One logged day in a list.
struct EntryRow: View {
    @EnvironmentObject private var store: CycleStore
    let entry: DayEntry
    let cycleDay: Int?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            HandIcon(name: entry.flow.icon, size: 24, accent: Palette.period)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.day.mediumText)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    if let cycleDay {
                        Text(L10n.format("today.cycle_day", cycleDay))
                            .font(.footnote)
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
                Text(DaySummary.line(for: entry, in: store))
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkSoft)
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(.vertical, 4)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// Every logged day, newest first, with a search over notes and symptoms.
struct JournalView: View {
    @EnvironmentObject private var store: CycleStore
    @State private var query = ""
    @State private var editedDay: CalendarDay?

    var body: some View {
        let results = Self.results(for: query, in: store)
        List {
            ForEach(results) { entry in
                Button { editedDay = entry.day } label: {
                    EntryRow(entry: entry, cycleDay: store.cycle(containing: entry.day)?.cycleDay(of: entry.day))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("Entry_\(entry.day.isoString)")
            }
            .listRowBackground(Palette.surface)
        }
        .overlay {
            if results.isEmpty {
                ContentUnavailableView(L10n["journal.no_results"], systemImage: "magnifyingglass")
            }
        }
        .scrollContentBackground(.hidden)
        .paperBackground()
        .searchable(
            text: $query,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: L10n["journal.prompt"]
        )
        .navigationTitle(L10n["journal.title"])
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editedDay) { LogView(day: $0, in: store) }
        .accessibilityIdentifier("JournalViewRoot")
    }

    static func results(for query: String, in store: CycleStore) -> [DayEntry] {
        let words = query.trimmingCharacters(in: .whitespaces)
        return store.entries.values
            .filter { entry in
                words.isEmpty || DaySummary.line(for: entry, in: store).localizedStandardContains(words)
            }
            .sorted { $0.day > $1.day }
    }
}
