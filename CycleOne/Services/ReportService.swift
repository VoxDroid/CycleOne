//
//  ReportService.swift
//  CycleOne
//

import UIKit

/// What goes into the report for a doctor, before any drawing.
struct ReportContent: Equatable {
    struct Fact: Equatable {
        let label: String
        let value: String
    }

    struct Row: Equatable {
        let cells: [String]
    }

    var subtitle = ""
    var facts: [Fact] = []
    var cycles: [Row] = []
    var symptoms: [Row] = []
    var medications: [String] = []
    var notes: [Row] = []

    /// - Parameters:
    ///   - cycleCount: How many completed cycles to include. The running one comes on top.
    ///   - includesNotes: Free text can be private, so it's left out unless asked for.
    init(store: CycleStore, cycleCount: Int, includesNotes: Bool) {
        let running = store.cycles.filter { $0.nextStart == nil }
        let cycles = Array(store.completedCycles.suffix(cycleCount)) + running
        let start = cycles.first?.start ?? store.today
        let entries = store.entries.filter { $0.key >= start && $0.key <= store.today }

        subtitle = L10n.format("report.covers", start.mediumText, store.today.mediumText)
        facts = Self.facts(about: cycles, entries: Array(entries.values), store: store)

        self.cycles = cycles.reversed().map { cycle in
            Row(cells: [
                cycle.start.mediumText,
                Self.length(of: cycle),
                L10n.days(cycle.periodLength),
                cycle.bleedingBetweenPeriods.isEmpty ? "–" : L10n.days(cycle.bleedingBetweenPeriods.count),
                Self.worstPain(in: entries.values.filter { cycle.contains($0.day) }),
            ])
        }

        symptoms = PatternFinder.patterns(entries: entries, cycles: cycles, length: store.statistics.cycleLength)
            .prefix(10)
            .map { pattern in
                Row(cells: [
                    store.symptom(id: pattern.id).title,
                    L10n.days(pattern.count),
                    pattern.usualDays == nil ? "–" : SymptomPatternSection.usualDays(pattern),
                ])
            }

        medications = store.medications.map { [$0.name, $0.detail].filter { !$0.isEmpty }.joined(separator: ", ") }

        if includesNotes {
            notes = entries.values.filter { !$0.notes.isEmpty }.sorted { $0.day > $1.day }
                .map { Row(cells: [$0.day.mediumText, $0.notes]) }
        }
    }

    /// The figures cover exactly the cycles in the table below them, long ones included.
    private static func facts(about cycles: [CycleSpan], entries: [DayEntry], store: CycleStore) -> [Fact] {
        let counted = cycles.filter { $0.counts && $0.nextStart != nil }
        let lengths = counted.compactMap(\.length)
        var facts: [Fact] = []
        func add(_ key: String, _ value: String) {
            facts.append(Fact(label: L10n.string(key), value: value))
        }

        if let shortest = lengths.min(), let longest = lengths.max() {
            let mean = Double(lengths.reduce(0, +)) / Double(lengths.count)
            add("report.average_cycle", L10n.days(Int(mean.rounded())))
            add("report.cycle_range", L10n.format("report.range_format", shortest, longest))
            add("report.average_period", L10n.days(Int(CycleEngine.median(of: counted.map(\.periodLength)).rounded())))
        }
        if let last = cycles.last {
            add("report.last_period", last.start.mediumText)
        }
        add("report.worst_pain", worstPain(in: entries))
        if store.situation != .tracking {
            add("settings.situation", store.situation.title)
        }
        if let plan = store.birthControl {
            add("section.birth_control", L10n.format("report.since", plan.method.title, plan.start.mediumText))
        }
        return facts
    }

    private static func length(of cycle: CycleSpan) -> String {
        guard let length = cycle.length else { return L10n.string("report.running") }
        return cycle.counts ? L10n.days(length) : L10n.format("report.left_out", L10n.days(length))
    }

    /// Never logged isn't the same as no pain.
    private static func worstPain(in entries: [DayEntry]) -> String {
        entries.compactMap(\.pain).max().map { "\($0)/10" } ?? L10n.string("log.not_logged")
    }
}

/// Lays a report out on A4 pages. Plain black type on white, because it will be printed or faxed.
final class ReportRenderer {
    static let page = CGRect(x: 0, y: 0, width: 595, height: 842)
    private static let margin: CGFloat = 48
    private var cursor: CGFloat = 0
    private var context: UIGraphicsPDFRendererContext?

    private var width: CGFloat {
        Self.page.width - Self.margin * 2
    }

    func render(_ content: ReportContent) -> Data {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: L10n.string("report.title")]
        let renderer = UIGraphicsPDFRenderer(bounds: Self.page, format: format)
        return renderer.pdfData { context in
            self.context = context
            newPage()
            text(L10n.string("report.title"), font: .systemFont(ofSize: 24, weight: .bold))
            text(content.subtitle, font: .systemFont(ofSize: 11), color: .darkGray, spacing: 18)

            for fact in content.facts {
                row([fact.label, fact.value], columns: [0.55, 0.45], font: .systemFont(ofSize: 12))
            }
            table(
                L10n.string("report.cycles"),
                header: [
                    "report.first_day", "report.cycle", "report.period", "report.between", "report.most_pain",
                ],
                rows: content.cycles,
                columns: [0.24, 0.24, 0.16, 0.18, 0.18]
            )
            table(
                L10n.string("report.symptoms"),
                header: ["report.symptom", "report.logged_on", "report.usually"],
                rows: content.symptoms,
                columns: [0.42, 0.24, 0.34]
            )
            table(
                L10n.string("report.medications"),
                header: [],
                rows: content.medications.map { ReportContent.Row(cells: [$0]) },
                columns: [1]
            )
            table(L10n.string("report.notes"), header: [], rows: content.notes, columns: [0.24, 0.76])

            cursor += 16
            text(L10n.string("report.footer"), font: .systemFont(ofSize: 9), color: .darkGray)
        }
    }

    private func newPage() {
        context?.beginPage()
        cursor = Self.margin
    }

    private func height(of string: String, font: UIFont, width: CGFloat) -> CGFloat {
        let bounds = NSString(string: string).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font],
            context: nil
        )
        return ceil(bounds.height)
    }

    private func makeRoom(for height: CGFloat) {
        if cursor + height > Self.page.height - Self.margin {
            newPage()
        }
    }

    private func text(_ string: String, font: UIFont, color: UIColor = .black, spacing: CGFloat = 4) {
        let height = height(of: string, font: font, width: width)
        makeRoom(for: height)
        NSString(string: string).draw(
            with: CGRect(x: Self.margin, y: cursor, width: width, height: height),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font, .foregroundColor: color],
            context: nil
        )
        cursor += height + spacing
    }

    private func row(_ cells: [String], columns: [CGFloat], font: UIFont, color: UIColor = .black) {
        let heights = zip(cells, columns).map { height(of: $0, font: font, width: $1 * width - 8) }
        let rowHeight = heights.max() ?? 0
        makeRoom(for: rowHeight + 11)

        var left = Self.margin
        for (cell, share) in zip(cells, columns) {
            NSString(string: cell).draw(
                with: CGRect(x: left, y: cursor + 5, width: share * width - 8, height: rowHeight),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: [.font: font, .foregroundColor: color],
                context: nil
            )
            left += share * width
        }
        cursor += rowHeight + 10

        UIColor(white: 0.82, alpha: 1).setFill()
        UIRectFill(CGRect(x: Self.margin, y: cursor, width: width, height: 0.5))
        cursor += 1
    }

    private func table(_ title: String, header: [String], rows: [ReportContent.Row], columns: [CGFloat]) {
        guard !rows.isEmpty else { return }
        cursor += 20
        // Keeps a heading from sitting alone at the foot of a page.
        makeRoom(for: 90)
        text(title, font: .systemFont(ofSize: 15, weight: .semibold))
        if !header.isEmpty {
            row(
                header.map { L10n.string($0) },
                columns: columns,
                font: .systemFont(ofSize: 10),
                color: .darkGray
            )
        }
        for entry in rows {
            row(entry.cells, columns: columns, font: .systemFont(ofSize: 11))
        }
    }
}
