//
//  HistoryViews.swift
//  CycleOne
//

import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var store: CycleStore

    var body: some View {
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
                    CycleRow(cycle: cycle, longest: store.cycles.compactMap(\.length).max() ?? 1)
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
            // The bar compares lengths at a glance: rose for the period, teal for the rest.
            GeometryReader { proxy in
                let unit = proxy.size.width / CGFloat(longest)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Palette.fertile.opacity(cycle.isExcluded ? 0.25 : 0.55))
                        .frame(width: unit * CGFloat(min(cycle.length ?? cycle.periodLength, longest)))
                    Capsule()
                        .fill(Palette.period.opacity(cycle.isExcluded ? 0.4 : 1))
                        .frame(width: unit * CGFloat(min(cycle.periodLength, longest)))
                }
            }
            .frame(height: 8)
            if cycle.isExcluded {
                Text(L10n["history.left_out"])
                    .font(.footnote)
                    .foregroundStyle(Palette.inkSoft)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

struct CycleDetailView: View {
    @EnvironmentObject private var store: CycleStore
    let start: CalendarDay
    @State private var editedDay: CalendarDay?

    var body: some View {
        List {
            if let cycle = store.cycle(containing: start) {
                Section {
                    fact(L10n["report.cycle"], cycle.length.map { L10n.days($0) } ?? L10n["history.current"])
                    fact(L10n["report.period"], L10n.days(cycle.periodLength))
                    if !cycle.bleedingBetweenPeriods.isEmpty {
                        fact(
                            L10n["history.between_periods"],
                            cycle.bleedingBetweenPeriods.map(\.shortText).joined(separator: ", ")
                        )
                    }
                }
                .listRowBackground(Palette.surface)

                Section {
                    Toggle(L10n["history.leave_out"], isOn: Binding(
                        get: { cycle.isExcluded },
                        set: { store.setExcluded($0, cycle: cycle) }
                    ))
                    .accessibilityIdentifier("Cycle_Exclude")
                } footer: {
                    Text(L10n["history.leave_out_help"])
                }
                .listRowBackground(Palette.surface)

                Section(L10n["history.days"]) {
                    ForEach(days(in: cycle)) { entry in
                        Button { editedDay = entry.day } label: {
                            EntryRow(entry: entry, cycleDay: cycle.cycleDay(of: entry.day))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("Entry_\(entry.day.isoString)")
                    }
                }
                .listRowBackground(Palette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .paperBackground()
        .navigationTitle(start.mediumText)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editedDay) { day in
            LogView(entry: store.entry(on: day))
        }
        .accessibilityIdentifier("CycleDetailRoot")
    }

    private func days(in cycle: CycleSpan) -> [DayEntry] {
        store.entries.values.filter { cycle.contains($0.day) }.sorted { $0.day < $1.day }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        LabeledContent(label, value: value)
            .foregroundStyle(Palette.ink)
    }
}

/// One logged day in a list.
struct EntryRow: View {
    @EnvironmentObject private var store: CycleStore
    let entry: DayEntry
    let cycleDay: Int?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            FlowDrop(flow: entry.flow, size: 18)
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
                Text(Self.text(for: entry, in: store))
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkSoft)
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(.vertical, 4)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    static func text(for entry: DayEntry, in store: CycleStore) -> String {
        DaySummary.facts(for: entry, in: store).map(\.shortText).joined(separator: " · ")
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
        .sheet(item: $editedDay) { day in
            LogView(entry: store.entry(on: day))
        }
        .accessibilityIdentifier("JournalViewRoot")
    }

    static func results(for query: String, in store: CycleStore) -> [DayEntry] {
        let words = query.trimmingCharacters(in: .whitespaces)
        return store.entries.values
            .filter { entry in
                words.isEmpty || EntryRow.text(for: entry, in: store).localizedStandardContains(words)
            }
            .sorted { $0.day > $1.day }
    }
}

struct ComparedFact: Equatable {
    let label: String
    let first: String
    let second: String
}

/// Two completed cycles side by side.
struct CompareView: View {
    @EnvironmentObject private var store: CycleStore
    /// Newest first. There are always at least two.
    let cycles: [CycleSpan]
    @State private var first: Int
    @State private var second: Int

    init(cycles: [CycleSpan]) {
        self.cycles = cycles
        _first = State(initialValue: 0)
        _second = State(initialValue: 1)
    }

    var body: some View {
        List {
            Section {
                picker(L10n["compare.first"], $first, id: "Compare_First")
                picker(L10n["compare.second"], $second, id: "Compare_Second")
            }
            .listRowBackground(Palette.surface)

            Section {
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 14) {
                    GridRow {
                        Color.clear.frame(width: 0, height: 0)
                        Text(cycles[first].start.shortText)
                        Text(cycles[second].start.shortText)
                    }
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkSoft)
                    .accessibilityHidden(true)
                    ForEach(Self.rows(cycles[first], cycles[second], in: store), id: \.label) { row in
                        GridRow {
                            Text(row.label)
                                .foregroundStyle(Palette.inkSoft)
                            Text(row.first)
                                .fixedSize(horizontal: false, vertical: true)
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(row.second)
                                .fixedSize(horizontal: false, vertical: true)
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .foregroundStyle(Palette.ink)
                .padding(.vertical, 6)
            }
            .listRowBackground(Palette.surface)
        }
        .scrollContentBackground(.hidden)
        .paperBackground()
        .navigationTitle(L10n["compare.title"])
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("CompareViewRoot")
    }

    private func picker(_ title: String, _ selection: Binding<Int>, id: String) -> some View {
        Picker(title, selection: selection) {
            ForEach(cycles.indices, id: \.self) { index in
                Text(cycles[index].start.mediumText).tag(index)
            }
        }
        .accessibilityIdentifier(id)
    }

    static func rows(
        _ first: CycleSpan,
        _ second: CycleSpan,
        in store: CycleStore
    ) -> [ComparedFact] {
        func entries(_ cycle: CycleSpan) -> [DayEntry] {
            store.entries.values.filter { cycle.contains($0.day) }
        }

        func topSymptoms(_ cycle: CycleSpan) -> String {
            var counts: [String: Int] = [:]
            entries(cycle).flatMap(\.symptoms).forEach { counts[$0, default: 0] += 1 }
            let top = counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(3)
            return top.isEmpty ? "–" : top.map { store.symptom(id: $0.key).title }.joined(separator: ", ")
        }

        func row(_ label: String, _ value: (CycleSpan) -> String) -> ComparedFact {
            ComparedFact(label: label, first: value(first), second: value(second))
        }

        return [
            row(L10n["report.cycle"]) { L10n.days($0.length ?? 0) },
            row(L10n["report.period"]) { L10n.days($0.periodLength) },
            row(L10n["report.most_pain"]) { "\(entries($0).map(\.pain).max() ?? 0)/10" },
            row(L10n["section.symptoms"], topSymptoms),
        ]
    }
}

struct ReportView: View {
    @EnvironmentObject private var store: CycleStore
    @State private var cycleCount = 6
    @State private var includesNotes = false
    @State private var file: URL?

    static let choices = [3, 6, 12]

    var body: some View {
        List {
            Section {
                Picker(L10n["report.how_many"], selection: $cycleCount) {
                    ForEach(Self.choices, id: \.self) { count in
                        Text(L10n.format("report.last_cycles", count)).tag(count)
                    }
                }
                .accessibilityIdentifier("Report_Count")
                Toggle(L10n["report.include_notes"], isOn: $includesNotes)
                    .accessibilityIdentifier("Report_Notes")
            } footer: {
                Text(L10n["report.help"])
            }
            .listRowBackground(Palette.surface)

            if let url = file {
                Section {
                    ShareLink(item: url) {
                        Label(L10n["report.share"], systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("Report_Share")
                }
                .listRowBackground(Palette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .paperBackground()
        .navigationTitle(L10n["report.title"])
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("ReportViewRoot")
        .onChange(of: cycleCount, initial: true) { makeFile() }
        .onChange(of: includesNotes) { makeFile() }
    }

    private func makeFile() {
        file = Self.file(for: store, cycleCount: cycleCount, includesNotes: includesNotes)
    }

    static func file(for store: CycleStore, cycleCount: Int, includesNotes: Bool) -> URL? {
        let content = ReportContent(store: store, cycleCount: cycleCount, includesNotes: includesNotes)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("CycleOne \(store.today.isoString).pdf")
        try? ReportRenderer().render(content).write(to: url, options: [.atomic, .completeFileProtection])
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}
