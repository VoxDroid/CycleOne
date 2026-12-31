//
//  InsightCharts.swift
//  CycleOne
//

import Charts
import SwiftUI

/// Day 1 and the end of each week, which is how people count a cycle.
enum CycleAxis {
    static func marks(through lastDay: Int) -> [Int] {
        [1] + stride(from: 7, through: max(lastDay, 7), by: 7)
    }
}

private extension View {
    /// The numbers sit right under their lines and are never cut short, which Charts would do near the edge.
    func weekAxis(through lastDay: Int) -> some View {
        let days = CycleAxis.marks(through: lastDay)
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

// MARK: - Temperature

struct TemperatureSection: View {
    @EnvironmentObject private var store: CycleStore
    /// The first day of the cycle that is shown.
    @State private var picked: CalendarDay?

    var body: some View {
        let cycles = Self.cycles(with: store.entries, cycles: store.cycles)
        if let cycle = cycles.first(where: { $0.start == picked }) ?? cycles.first {
            let readings = Self.readings(in: cycle, entries: store.entries)
            let shift = CycleEngine.temperatureShift(in: readings.map(\.observation), cycleStart: cycle.start)
            Panel(L10n["insights.temperature"]) {
                VStack(alignment: .leading, spacing: 14) {
                    if cycles.count > 1 {
                        Picker(L10n["insights.temperature_cycle"], selection: Binding(
                            get: { cycle.start },
                            set: { picked = $0 }
                        )) {
                            ForEach(cycles) { Text($0.start.mediumText).tag($0.start) }
                        }
                        .labelsHidden()
                        .accessibilityLabel(L10n["insights.temperature_cycle"])
                        .accessibilityIdentifier("Insights_TemperatureCycle")
                    }
                    TemperatureChart(
                        points: readings.compactMap { entry in
                            entry.temperature.map {
                                TemperaturePoint(
                                    day: cycle.cycleDay(of: entry.day),
                                    celsius: $0,
                                    isIgnored: entry.ignoresTemperature
                                )
                            }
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
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
            }
            // Without this the name would take the place of the ones inside.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("Insights_Temperature")
        }
    }

    /// Cycles with enough readings to draw, newest first.
    static func cycles(with entries: [CalendarDay: DayEntry], cycles: [CycleSpan]) -> [CycleSpan] {
        cycles.reversed().filter { readings(in: $0, entries: entries).count >= 3 }
    }

    static func readings(in cycle: CycleSpan, entries: [CalendarDay: DayEntry]) -> [DayEntry] {
        entries.values.filter { cycle.contains($0.day) && $0.temperature != nil }.sorted { $0.day < $1.day }
    }
}

struct TemperaturePoint: Equatable, Identifiable {
    let day: Int
    let celsius: Double
    let isIgnored: Bool

    var id: Int {
        day
    }
}

struct TemperatureChart: View {
    let points: [TemperaturePoint]
    let coverline: Double?
    let unit: TemperatureUnit

    var body: some View {
        let values = points.map { unit.value(fromCelsius: $0.celsius) }
        let low = (values.min() ?? 0) - 0.15
        let high = (values.max() ?? 0) + 0.15
        let lastDay = max(points.map(\.day).max() ?? 1, 14)
        Chart {
            ForEach(points.filter { !$0.isIgnored }) { point in
                LineMark(
                    x: .value(L10n["today.day"], point.day),
                    y: .value(unit.symbol, unit.value(fromCelsius: point.celsius))
                )
                .foregroundStyle(Palette.fertileText)
            }
            ForEach(points) { point in
                PointMark(
                    x: .value(L10n["today.day"], point.day),
                    y: .value(unit.symbol, unit.value(fromCelsius: point.celsius))
                )
                .foregroundStyle(point.isIgnored ? Palette.inkSoft.opacity(0.5) : Palette.fertileText)
                .symbolSize(34)
                .accessibilityLabel(L10n.format("today.cycle_day", point.day))
                .accessibilityValue(unit.text(point.celsius))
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
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { mark in
                AxisGridLine()
                AxisValueLabel {
                    Text(verbatim: L10n.number(mark.as(Double.self) ?? 0, decimals: 1))
                        .monospacedDigit()
                        .padding(.trailing, 6)
                }
            }
        }
        .frame(height: 190)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

// MARK: - Symptoms

/// A row for each symptom and a square for each cycle day. The stronger the color, the more cycles had it.
struct SymptomPatternSection: View {
    @EnvironmentObject private var store: CycleStore
    let patterns: [SymptomPattern]
    let length: Int
    @State private var showsAll: Bool

    static let shownAtFirst = 6

    init(patterns: [SymptomPattern], length: Int) {
        self.patterns = patterns
        self.length = length
        _showsAll = State(initialValue: false)
    }

    var body: some View {
        if !patterns.isEmpty {
            Panel(L10n["insights.symptoms"]) {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(showsAll ? patterns : Array(patterns.prefix(Self.shownAtFirst))) { pattern in
                        let symptom = store.symptom(id: pattern.id)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 10) {
                                HandIcon(name: symptom.icon, size: 22, accent: symptom.tint)
                                Text(symptom.title)
                                    .foregroundStyle(Palette.ink)
                                Spacer()
                                Text(Self.usualDays(pattern))
                                    .font(.subheadline)
                                    .foregroundStyle(Palette.inkSoft)
                                    .multilineTextAlignment(.trailing)
                            }
                            FrequencyStrip(values: pattern.frequencyByDay, color: symptom.tint)
                                .frame(height: 16)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    DayScale(length: length)
                    Text(L10n["insights.symptoms_help"])
                        .font(.footnote)
                        .foregroundStyle(Palette.inkSoft)
                    if patterns.count > Self.shownAtFirst, !showsAll {
                        Button(L10n["insights.show_all"]) { showsAll = true }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("Insights_AllSymptoms")
                    }
                }
                .padding(16)
            }
            // Without this the name would take the place of the ones inside.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("Insights_Symptoms")
        }
    }

    static func usualDays(_ pattern: SymptomPattern) -> String {
        guard let days = pattern.usualDays else {
            return L10n.format("insights.logged_days", L10n.days(pattern.count))
        }
        return days.lowerBound == days.upperBound
            ? L10n.format("today.cycle_day", days.lowerBound)
            : L10n.format("insights.days_range", days.lowerBound, days.upperBound)
    }
}

struct FrequencyStrip: View {
    let values: [Double]
    let color: Color

    var body: some View {
        Canvas { context, size in
            let step = size.width / CGFloat(values.count)
            for (index, value) in values.enumerated() {
                let square = CGRect(x: CGFloat(index) * step, y: 0, width: step - 1.5, height: size.height)
                let shade = value > 0 ? color.opacity(0.3 + 0.7 * min(value, 1)) : Palette.sunken
                context.fill(Path(roundedRect: square, cornerRadius: 3), with: .color(shade))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The day numbers under a row of squares.
private struct DayScale: View {
    let length: Int

    var body: some View {
        GeometryReader { proxy in
            let step = proxy.size.width / CGFloat(length)
            ForEach(CycleAxis.marks(through: length).filter { $0 <= length }, id: \.self) { day in
                Text("\(day)")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(Palette.inkSoft)
                    .fixedSize()
                    .position(x: (CGFloat(day) - 0.5) * step, y: 7)
            }
        }
        .frame(height: 14)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityHidden(true)
    }
}

// MARK: - Pain and mood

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
                        width: 6
                    )
                    .foregroundStyle(Palette.bodySigns)
                    .cornerRadius(3)
                    .accessibilityLabel(L10n.format("today.cycle_day", point.day))
                    .accessibilityValue(PainScale.description(of: Int(point.pain.rounded())))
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

/// How people felt in each phase, with a face for each mood and the number of days.
struct MoodSection: View {
    let phases: [(phase: CyclePhase, shares: [MoodShare])]

    var body: some View {
        if !phases.isEmpty {
            Panel(L10n["insights.moods"]) {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(phases, id: \.phase) { item in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(item.phase.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Palette.ink)
                            WrapLayout(spacing: 8) {
                                ForEach(item.shares) { share in
                                    LoggedPill(
                                        icon: share.mood.icon,
                                        text: L10n.labeled(share.mood.title, L10n.days(share.count)),
                                        tint: share.mood.tint
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .accessibilityIdentifier("Insights_Moods")
        }
    }
}
