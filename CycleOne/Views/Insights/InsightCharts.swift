//
//  InsightCharts.swift
//  CycleOne
//

import Charts
import SwiftUI

struct CycleLengthChart: View {
    let cycles: [CycleSpan]
    let average: Int

    private var shown: [CycleSpan] {
        Array(cycles.suffix(12))
    }

    var body: some View {
        if cycles.count >= 2 {
            Panel(L10n["insights.cycle_lengths"]) {
                Chart {
                    ForEach(shown) { cycle in
                        BarMark(
                            x: .value(L10n["report.first_day"], cycle.start.isoString),
                            y: .value(L10n["report.cycle"], cycle.length ?? 0),
                            width: .ratio(0.55)
                        )
                        .foregroundStyle(cycle.isExcluded ? Palette.hairline : Palette.fertile)
                        .cornerRadius(4)
                        BarMark(
                            x: .value(L10n["report.first_day"], cycle.start.isoString),
                            y: .value(L10n["report.period"], cycle.periodLength),
                            width: .ratio(0.55),
                            stacking: .unstacked
                        )
                        .foregroundStyle(cycle.isExcluded ? Palette.inkSoft : Palette.period)
                        .cornerRadius(4)
                    }
                    RuleMark(y: .value(L10n["insights.usual_cycle"], average))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                        .foregroundStyle(Palette.ink)
                        .annotation(position: .top, alignment: .trailing) {
                            Text(L10n.days(average))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Palette.ink)
                        }
                }
                .chartXAxis {
                    AxisMarks { mark in
                        AxisValueLabel {
                            Text(Self.monthName(for: mark.as(String.self)))
                                .font(.caption2)
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4))
                }
                .frame(height: 210)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .padding(16)
            }
        }
    }
}

extension CycleLengthChart {
    static func monthName(for isoDay: String?) -> String {
        isoDay.flatMap(CalendarDay.init(isoString:)).map { CalendarMonth(containing: $0).shortName } ?? ""
    }
}

struct TemperatureSection: View {
    @EnvironmentObject private var store: CycleStore

    var body: some View {
        if let cycle = store.currentCycle {
            let readings = Self.readings(in: cycle, entries: store.entries)
            if readings.count >= 3 {
                let shift = CycleEngine.temperatureShift(in: readings.map(\.observation))
                Panel(L10n["insights.temperature"]) {
                    VStack(alignment: .leading, spacing: 12) {
                        TemperatureChart(
                            points: readings.compactMap { entry in
                                entry.temperature.map { (day: cycle.cycleDay(of: entry.day), celsius: $0) }
                            },
                            coverline: shift?.coverline,
                            unit: store.settings.temperatureUnit
                        )
                        Text(
                            shift.map { L10n.format("insights.temperature_rise", $0.firstHighDay.shortText) }
                                ?? L10n["insights.temperature_no_rise"]
                        )
                        .font(.subheadline)
                        .foregroundStyle(Palette.inkSoft)
                    }
                    .padding(16)
                }
            }
        }
    }

    static func readings(in cycle: CycleSpan, entries: [CalendarDay: DayEntry]) -> [DayEntry] {
        entries.values.filter { cycle.contains($0.day) && $0.temperature != nil }.sorted { $0.day < $1.day }
    }
}

/// Day 1 and the end of each week, which is how people count a cycle.
private let weekMarks = [1, 7, 14, 21, 28, 35, 42]

private extension View {
    /// The numbers sit right under their lines and are never cut short, which Charts would do near the edge.
    func weekAxis(through lastDay: Int) -> some View {
        let days = weekMarks.filter { $0 <= lastDay }
        return chartXAxis {
            AxisMarks(values: days) { mark in
                AxisGridLine()
                AxisValueLabel(anchor: .top, collisionResolution: .disabled) {
                    Text(verbatim: "\(days[mark.index])").fixedSize()
                }
            }
        }
    }
}

struct TemperatureChart: View {
    let points: [(day: Int, celsius: Double)]
    let coverline: Double?
    let unit: TemperatureUnit

    var body: some View {
        let values = points.map { unit.value(fromCelsius: $0.celsius) }
        let low = (values.min() ?? 0) - 0.1
        let high = (values.max() ?? 0) + 0.1
        let lastDay = max(points.map(\.day).max() ?? 1, 14)
        Chart {
            ForEach(points, id: \.day) { point in
                LineMark(
                    x: .value(L10n["today.day"], point.day),
                    y: .value(unit.symbol, unit.value(fromCelsius: point.celsius))
                )
                .foregroundStyle(Palette.fertileText)
                PointMark(
                    x: .value(L10n["today.day"], point.day),
                    y: .value(unit.symbol, unit.value(fromCelsius: point.celsius))
                )
                .foregroundStyle(Palette.fertileText)
                .symbolSize(30)
            }
            if let coverline {
                RuleMark(y: .value(L10n["insights.coverline"], unit.value(fromCelsius: coverline)))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .foregroundStyle(Palette.ink)
            }
        }
        .chartYScale(domain: low ... high)
        .chartXScale(domain: 0.5 ... Double(lastDay) + 0.5)
        .weekAxis(through: lastDay)
        .frame(height: 180)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// A row for each symptom and a square for each cycle day. The darker the square, the more cycles had it.
struct SymptomPatternSection: View {
    @EnvironmentObject private var store: CycleStore

    var body: some View {
        let patterns = PatternFinder.patterns(
            entries: store.entries,
            cycles: store.cycles,
            length: store.statistics.cycleLength
        )
        if !patterns.isEmpty {
            Panel(L10n["insights.symptoms"]) {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(patterns.prefix(6)) { pattern in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(store.symptom(id: pattern.id).title)
                                    .foregroundStyle(Palette.ink)
                                Spacer()
                                Text(Self.usualDays(pattern))
                                    .font(.subheadline)
                                    .foregroundStyle(Palette.inkSoft)
                            }
                            FrequencyStrip(values: pattern.frequencyByDay)
                                .frame(height: 16)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Text(L10n["insights.symptoms_help"])
                        .font(.footnote)
                        .foregroundStyle(Palette.inkSoft)
                }
                .padding(16)
            }
            .accessibilityIdentifier("Insights_Symptoms")
        }
    }

    static func usualDays(_ pattern: SymptomPattern) -> String {
        let days = pattern.usualDays
        return days.lowerBound == days.upperBound
            ? L10n.format("today.cycle_day", days.lowerBound)
            : L10n.format("insights.days_range", days.lowerBound, days.upperBound)
    }
}

struct FrequencyStrip: View {
    let values: [Double]

    var body: some View {
        Canvas { context, size in
            let step = size.width / CGFloat(values.count)
            for (index, value) in values.enumerated() {
                let square = CGRect(x: CGFloat(index) * step, y: 0, width: step - 1.5, height: size.height)
                let color = value > 0 ? Palette.period.opacity(0.25 + 0.75 * min(value, 1)) : Palette.sunken
                context.fill(Path(roundedRect: square, cornerRadius: 2), with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }
}

struct PainChart: View {
    let points: [(day: Int, pain: Double)]
    /// Days in a usual cycle.
    let length: Int

    var body: some View {
        if points.contains(where: { $0.pain > 0 }) {
            Panel(L10n["insights.pain"]) {
                Chart(points, id: \.day) { point in
                    BarMark(
                        x: .value(L10n["today.day"], point.day),
                        y: .value(L10n["section.pain"], point.pain),
                        width: 5
                    )
                    .foregroundStyle(Palette.period)
                    .cornerRadius(2)
                }
                .chartYScale(domain: 0 ... 10)
                .chartXScale(domain: 0.5 ... Double(length) + 0.5)
                .weekAxis(through: length)
                .chartYAxis { AxisMarks(position: .leading, values: [0, 5, 10]) }
                .frame(height: 150)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .padding(16)
            }
        }
    }
}

struct MoodSection: View {
    let counts: [(mood: Mood, count: Int)]

    var body: some View {
        if !counts.isEmpty {
            let most = counts.map(\.count).max() ?? 1
            Panel(L10n["insights.moods"]) {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                    ForEach(counts, id: \.mood) { item in
                        GridRow {
                            Text(item.mood.title)
                                .foregroundStyle(Palette.ink)
                                .gridColumnAlignment(.leading)
                            GeometryReader { proxy in
                                Capsule()
                                    .fill(Palette.fertile)
                                    .frame(width: max(proxy.size.width * CGFloat(item.count) / CGFloat(most), 6))
                            }
                            .frame(height: 10)
                            Text("\(item.count)")
                                .monospacedDigit()
                                .foregroundStyle(Palette.inkSoft)
                                .gridColumnAlignment(.trailing)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(item.mood.title), \(L10n.days(item.count))")
                    }
                }
                .padding(16)
            }
        }
    }
}
