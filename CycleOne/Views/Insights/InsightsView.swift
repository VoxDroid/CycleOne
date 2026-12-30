//
//  InsightsView.swift
//  CycleOne
//

import SwiftUI

struct InsightsView: View {
    @EnvironmentObject private var store: CycleStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    if store.entries.isEmpty {
                        ContentUnavailableView(
                            L10n["insights.empty_title"],
                            systemImage: "chart.xyaxis.line",
                            description: Text(L10n["insights.empty_message"])
                        )
                        .padding(.top, 80)
                    } else {
                        AverageSummary(statistics: store.statistics)
                        notes
                        CycleLengthChart(cycles: store.completedCycles, average: store.statistics.cycleLength)
                        TemperatureSection()
                        SymptomPatternSection()
                        PainChart(
                            points: PatternFinder.painByDay(
                                entries: store.entries,
                                cycles: store.cycles,
                                length: store.statistics.cycleLength
                            ),
                            length: store.statistics.cycleLength
                        )
                        MoodSection(counts: PatternFinder.moodCounts(entries: store.entries))
                        links
                    }
                }
                .padding(20)
                .readableWidth()
            }
            .paperBackground()
            .navigationTitle(L10n["tab.insights"])
            .navigationBarTitleDisplayMode(.inline)
        }
        .accessibilityIdentifier("InsightsViewRoot")
    }

    @ViewBuilder
    private var notes: some View {
        let notes = HealthNote.notes(for: store.cycles, entries: store.entries, today: store.today)
        if !notes.isEmpty {
            HealthNotesPanel(notes: notes)
        }
    }

    private var links: some View {
        Panel(L10n["insights.more"]) {
            link(L10n["history.title"], icon: "clock", id: "Insights_History") { HistoryView() }
            RowDivider()
            link(L10n["journal.title"], icon: "magnifyingglass", id: "Insights_Journal") { JournalView() }
            if store.completedCycles.count >= 2 {
                RowDivider()
                link(L10n["compare.title"], icon: "arrow.left.arrow.right", id: "Insights_Compare") {
                    CompareView(cycles: store.completedCycles.reversed())
                }
            }
            RowDivider()
            link(L10n["report.title"], icon: "doc.text", id: "Insights_Report") { ReportView() }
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
                Image(systemName: icon)
                    .frame(width: 24)
                    .foregroundStyle(.tint)
                Text(title)
                    .foregroundStyle(Palette.ink)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.inkSoft)
            }
            .padding(16)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

/// The averages as a sentence with two big numbers, then what the estimate is built on.
struct AverageSummary: View {
    let statistics: CycleStatistics

    var body: some View {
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private var figures: some View {
        figure(statistics.cycleLength, L10n["insights.usual_cycle"])
        figure(statistics.periodLength, L10n["insights.usual_period"])
    }

    private func figure(_ days: Int, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.days(days))
                .font(.largeTitle.bold())
                .foregroundStyle(Palette.ink)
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

    var body: some View {
        Panel(L10n["note.title"]) {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(notes) { note in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(note.text)
                            .foregroundStyle(Palette.ink)
                        Link(note.source, destination: note.link)
                            .font(.footnote)
                    }
                }
                Text(L10n["note.footer"])
                    .font(.footnote)
                    .foregroundStyle(Palette.inkSoft)
            }
            .padding(16)
        }
        .accessibilityIdentifier("Insights_HealthNotes")
    }
}
