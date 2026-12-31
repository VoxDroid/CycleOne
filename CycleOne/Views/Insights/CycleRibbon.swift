//
//  CycleRibbon.swift
//  CycleOne
//

import SwiftUI

/// One cycle as a strip: rose for the period, teal for the fertile days, and a line for the rest.
/// Strips drawn against the same `longest` can be compared at a glance.
struct CycleRibbon: View {
    @EnvironmentObject private var store: CycleStore
    let cycle: CycleSpan
    /// Days that fit in the whole width.
    let longest: Int

    var body: some View {
        let shown = Self.shownDays(of: cycle, today: store.today)
        let ovulation = store.showsFertility && !cycle.isPaused ? store.ovulation(around: cycle.start) : nil
        Canvas { context, size in
            let day = size.width / CGFloat(max(longest, 1))
            let middle = size.height / 2

            func bar(_ from: Int, _ through: Int, height: CGFloat, color: Color) {
                let first = max(from, 0)
                let last = min(through, longest - 1)
                guard first <= last else { return }
                let rect = CGRect(
                    x: CGFloat(first) * day,
                    y: middle - height / 2,
                    width: CGFloat(last - first + 1) * day,
                    height: height
                )
                context.fill(Path(roundedRect: rect, cornerRadius: height / 2), with: .color(color))
            }

            bar(0, shown - 1, height: 3, color: Palette.inkSoft.opacity(0.45))
            if let ovulation {
                let start = ovulation.window.lowerBound - cycle.start
                let end = min(ovulation.window.upperBound - cycle.start, shown - 1)
                bar(max(start, cycle.periodLength), end, height: 8, color: Palette.fertile)
            }
            bar(0, cycle.periodLength - 1, height: 14, color: Palette.period)
            for bleeding in cycle.bleedingBetweenPeriods {
                bar(bleeding - cycle.start, bleeding - cycle.start, height: 7, color: Palette.period)
            }
        }
        .frame(height: 16)
        .opacity(cycle.counts ? 1 : 0.45)
        .accessibilityHidden(true)
    }

    /// The running cycle ends today.
    static func shownDays(of cycle: CycleSpan, today: CalendarDay) -> Int {
        max(cycle.length ?? cycle.cycleDay(of: today), cycle.periodLength)
    }
}

/// The latest cycles under each other, with the first day in front and the length behind.
struct CycleRibbons: View {
    @EnvironmentObject private var store: CycleStore
    @Environment(\.dynamicTypeSize) private var typeSize
    let cycles: [CycleSpan]

    var body: some View {
        let longest = cycles.map { CycleRibbon.shownDays(of: $0, today: store.today) }.max() ?? 1
        VStack(spacing: 14) {
            ForEach(cycles) { cycle in
                Group {
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                start(of: cycle)
                                Spacer()
                                length(of: cycle)
                            }
                            CycleRibbon(cycle: cycle, longest: longest)
                        }
                    } else {
                        HStack(spacing: 12) {
                            start(of: cycle).frame(width: 58, alignment: .leading)
                            CycleRibbon(cycle: cycle, longest: longest)
                            length(of: cycle).frame(width: 34, alignment: .trailing)
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(CycleRow.spokenText(for: cycle, in: store))
            }
        }
    }

    private func start(of cycle: CycleSpan) -> some View {
        Text(cycle.start.shortText)
            .font(.subheadline)
            .foregroundStyle(Palette.inkSoft)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private func length(of cycle: CycleSpan) -> some View {
        Text(cycle.length.map { "\($0)" } ?? "…")
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(Palette.ink)
    }
}
