//
//  InsightsView.swift
//  CycleOne
//

import SwiftUI

struct InsightsView: View {
    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    if store.entries.isEmpty {
                        EmptyInsights()
                    } else {
                        content
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 40)
                .readableWidth()
            }
            .paperBackground()
            .navigationTitle(L10n["tab.insights"])
            .navigationBarTitleDisplayMode(.inline)
        }
        .accessibilityIdentifier("InsightsViewRoot")
    }

    @ViewBuilder
    private var content: some View {
        let length = store.statistics.cycleLength
        let patterns = PatternFinder.patterns(entries: store.entries, cycles: store.cycles, length: length)
        if let finding = Finding.lead(patterns: patterns, statistics: store.statistics, store: store) {
            FindingCard(finding: finding)
        }
        AverageSummary(statistics: store.statistics)
        notes
        if store.completedCycles.count >= 2 {
            Panel(L10n["insights.cycle_lengths"]) {
                CycleRibbons(cycles: store.cycles.suffix(8).reversed())
                    .padding(16)
            }
            .accessibilityIdentifier("Insights_Cycles")
        }
        SymptomPatternSection(patterns: patterns, length: length)
        TemperatureSection()
        PainChart(
            points: PatternFinder.painByDay(entries: store.entries, cycles: store.cycles, length: length),
            length: length
        )
        MoodSection(phases: PatternFinder.moods(entries: store.entries, phase: store.phase))
        links
    }

    @ViewBuilder
    private var notes: some View {
        let notes = HealthNote.notes(
            for: store.cycles,
            statistics: store.statistics,
            entries: store.entries,
            today: store.today,
            situation: store.situation,
            usesHormones: store.birthControl?.method.isHormonal == true
        )
        .filter { !settings.hiddenNotes.contains(hiddenID(of: $0)) }
        if !notes.isEmpty {
            HealthNotesPanel(notes: notes) { settings.hiddenNotes.insert(hiddenID(of: $0)) }
        }
    }

    /// With the running cycle in it, so a note that is still true comes back with the next one.
    private func hiddenID(of note: HealthNote) -> String {
        "\(note.id) \(store.currentCycle?.start.isoString ?? "")"
    }

    private var links: some View {
        Panel(L10n["insights.more"]) {
            link(L10n["history.title"], icon: "action.history", id: "Insights_History") { HistoryView() }
            RowDivider()
            link(L10n["journal.title"], icon: "action.search", id: "Insights_Journal") { JournalView() }
            if store.completedCycles.count >= 2 {
                RowDivider()
                link(L10n["compare.title"], icon: "action.compare", id: "Insights_Compare") {
                    CompareView(cycles: store.completedCycles.reversed())
                }
            }
            RowDivider()
            link(L10n["report.title"], icon: "action.report", id: "Insights_Report") { ReportView() }
        }
    }

    private func link(
        _ title: String,
        icon: String,
        id: String,
        @ViewBuilder destination: @escaping () -> some View
    ) -> some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 14) {
                RowLabel(title: title, icon: icon, tint: Palette.period)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.inkSoft)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

private struct EmptyInsights: View {
    var body: some View {
        VStack(spacing: 14) {
            HandIcon(name: "settings.cycle", size: 64, accent: Palette.period)
            Text(L10n["insights.empty_title"])
                .font(.title3.bold())
                .foregroundStyle(Palette.ink)
            Text(L10n["insights.empty_message"])
                .foregroundStyle(Palette.inkSoft)
        }
        .multilineTextAlignment(.center)
        .padding(.top, 90)
    }
}

/// The one thing worth knowing first, in a sentence.
struct Finding: Equatable {
    let text: String
    let icon: String
    let tint: Color

    /// A symptom that keeps its place in the cycle, or else how steady the cycles are.
    static func lead(patterns: [SymptomPattern], statistics: CycleStatistics, store: CycleStore) -> Finding? {
        if let habit = patterns.first(where: { $0.usualDays != nil && $0.cyclesWithIt >= 3 }) {
            let symptom = store.symptom(id: habit.id)
            return Finding(
                text: L10n.format(
                    "finding.symptom",
                    symptom.title,
                    SymptomPatternSection.usualDays(habit),
                    habit.cyclesWithIt
                ),
                icon: symptom.icon,
                tint: symptom.tint
            )
        }
        guard let shortest = statistics.shortest, let longest = statistics.longest, statistics.usedLengths.count >= 3
        else { return nil }
        return Finding(
            text: shortest == longest
                ? L10n.format("finding.same", shortest)
                : L10n.format("finding.range", shortest, longest),
            icon: "phase.period",
            tint: Palette.period
        )
    }
}

private struct FindingCard: View {
    let finding: Finding

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            HandIcon(name: finding.icon, size: 42, accent: finding.tint)
            Text(finding.text)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("Insights_Finding")
    }
}

/// The averages as two big numbers, then what the estimate is built on.
struct AverageSummary: View {
    let statistics: CycleStatistics

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 14) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 32) { figures }
                    VStack(alignment: .leading, spacing: 14) { figures }
                }
                Text(Self.basis(for: statistics))
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("Insights_Basis")
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private var figures: some View {
        figure(statistics.cycleLength, L10n["insights.usual_cycle"])
        figure(statistics.periodLength, L10n["insights.usual_period"])
    }

    private func figure(_ days: Int, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.days(days))
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(Palette.ink)
                .fixedSize()
            Text(label)
                .font(.subheadline)
                .foregroundStyle(Palette.inkSoft)
        }
        .accessibilityElement(children: .combine)
    }

    static func basis(for statistics: CycleStatistics) -> String {
        let count = statistics.usedLengths.count
        guard count > 0 else { return L10n["insights.basis_none"] }

        var sentences = [L10n.counted("insights.basis", count)]
        if let shortest = statistics.shortest, let longest = statistics.longest, count >= 2 {
            sentences.append(
                shortest == longest
                    ? L10n["insights.all_same"]
                    : L10n.format("insights.range", shortest, longest)
            )
        }
        if statistics.isIrregular {
            sentences.append(L10n["insights.irregular"])
        }
        if !statistics.skippedLengths.isEmpty {
            sentences.append(L10n.counted("insights.skipped", statistics.skippedLengths.count))
        }
        return L10n.paragraph(sentences)
    }
}

struct HealthNotesPanel: View {
    let notes: [HealthNote]
    let hide: (HealthNote) -> Void

    var body: some View {
        Panel(L10n["note.title"]) {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(notes) { note in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(note.text)
                            .foregroundStyle(Palette.ink)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 20) { actions(for: note) }
                            VStack(alignment: .leading, spacing: 0) { actions(for: note) }
                        }
                        .font(.footnote.weight(.semibold))
                        .underline()
                    }
                }
                Text(L10n["note.footer"])
                    .font(.footnote)
                    .foregroundStyle(Palette.inkSoft)
            }
            .padding(16)
        }
        // Without this the name would take the place of the ones inside.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("Insights_HealthNotes")
    }

    @ViewBuilder
    private func actions(for note: HealthNote) -> some View {
        Link(note.source, destination: note.link)
            .frame(minHeight: 44)
        Button(L10n["note.hide"]) { hide(note) }
            .frame(minHeight: 44)
            .accessibilityIdentifier("Note_Hide_\(note.id)")
    }
}
