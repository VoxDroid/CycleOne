//
//  CompareView.swift
//  CycleOne
//

import SwiftUI

struct ComparedFact: Equatable {
    let label: String
    let first: String
    let second: String
    /// "3 days longer", for the second one against the first.
    var difference: String?
}

/// Two completed cycles, one under the other.
struct CompareView: View {
    @EnvironmentObject private var store: CycleStore
    /// Newest first. There are always at least two.
    let cycles: [CycleSpan]
    @State private var pickedFirst: Int
    @State private var pickedSecond: Int

    /// Undo can take a cycle away while this page is open.
    private var first: Int {
        min(pickedFirst, cycles.count - 1)
    }

    private var second: Int {
        min(pickedSecond, cycles.count - 1)
    }

    init(cycles: [CycleSpan]) {
        self.cycles = cycles
        _pickedFirst = State(initialValue: 0)
        _pickedSecond = State(initialValue: 1)
    }

    var body: some View {
        let longest = max(cycles[first].length ?? 1, cycles[second].length ?? 1)
        ScrollView {
            VStack(spacing: 24) {
                Panel {
                    VStack(spacing: 18) {
                        choice(L10n["compare.first"], $pickedFirst, first, longest: longest, id: "Compare_First")
                        choice(L10n["compare.second"], $pickedSecond, second, longest: longest, id: "Compare_Second")
                    }
                    .padding(16)
                }
                Panel {
                    ForEach(Self.rows(cycles[first], cycles[second], in: store), id: \.label) { row in
                        if row.label != L10n["report.cycle"] { RowDivider() }
                        comparison(row)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 40)
            .readableWidth()
        }
        .paperBackground()
        .navigationTitle(L10n["compare.title"])
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("CompareViewRoot")
    }

    private func choice(_ title: String, _ selection: Binding<Int>, _ shown: Int, longest: Int,
                        id: String) -> some View
    {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .foregroundStyle(Palette.inkSoft)
                Spacer()
                Picker(title, selection: selection) {
                    ForEach(cycles.indices, id: \.self) { index in
                        Text(cycles[index].start.mediumText).tag(index)
                    }
                }
                .labelsHidden()
                .accessibilityLabel(title)
                .accessibilityIdentifier(id)
            }
            CycleRibbon(cycle: cycles[shown], longest: longest)
        }
    }

    private func comparison(_ row: ComparedFact) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(row.label)
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkSoft)
                Spacer()
                if let difference = row.difference {
                    Text(difference)
                        .font(.subheadline)
                        .foregroundStyle(Palette.inkSoft)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                ForEach([cycles[first], cycles[second]].indices, id: \.self) { index in
                    Text(index == 0 ? row.first : row.second)
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.label)
        .accessibilityValue([
            L10n.labeled(cycles[first].start.shortText, row.first),
            L10n.labeled(cycles[second].start.shortText, row.second),
        ].joined(separator: ", "))
    }

    static func rows(_ first: CycleSpan, _ second: CycleSpan, in store: CycleStore) -> [ComparedFact] {
        func entries(_ cycle: CycleSpan) -> [DayEntry] {
            store.entries.values.filter { cycle.contains($0.day) }
        }

        func topSymptoms(_ cycle: CycleSpan) -> String {
            var counts: [String: Int] = [:]
            entries(cycle).flatMap(\.symptoms).forEach { counts[$0, default: 0] += 1 }
            let top = counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(3)
            return top.isEmpty ? "–" : top.map { store.symptom(id: $0.key).title }.joined(separator: "\n")
        }

        func pain(_ cycle: CycleSpan) -> String {
            entries(cycle).compactMap(\.pain).max().map { "\($0)/10" } ?? L10n["log.not_logged"]
        }

        func days(_ label: String, _ one: Int, _ other: Int) -> ComparedFact {
            ComparedFact(
                label: label,
                first: L10n.days(one),
                second: L10n.days(other),
                difference: difference(from: one, to: other)
            )
        }

        return [
            days(L10n["report.cycle"], first.length ?? 0, second.length ?? 0),
            days(L10n["report.period"], first.periodLength, second.periodLength),
            ComparedFact(label: L10n["report.most_pain"], first: pain(first), second: pain(second)),
            ComparedFact(label: L10n["section.symptoms"], first: topSymptoms(first), second: topSymptoms(second)),
        ]
    }

    static func difference(from one: Int, to other: Int) -> String {
        if one == other { return L10n["compare.same"] }
        return L10n.format(other > one ? "compare.longer" : "compare.shorter", L10n.days(abs(other - one)))
    }
}
