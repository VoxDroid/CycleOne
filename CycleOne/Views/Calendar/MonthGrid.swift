//
//  MonthGrid.swift
//  CycleOne
//

import SwiftUI

/// How one day looks on the calendar.
struct DayMark: Equatable {
    enum Fill: Equatable {
        case none
        case period
        case lightPeriod
        case predictedPeriod
        case fertile
    }

    /// What was logged besides the flow, as one dot each.
    enum Dot: CaseIterable, Identifiable {
        case mood
        case body
        case fertility
        case other

        var id: Self {
            self
        }

        var color: Color {
            switch self {
            case .mood: Palette.mood
            case .body: Palette.bodySigns
            case .fertility: Palette.fertileText
            case .other: Palette.inkSoft
            }
        }
    }

    var fill: Fill = .none
    var isOvulation = false
    var flow: FlowLevel = .none
    var dots: [Dot] = []

    init(day: CalendarDay, store: CycleStore) {
        let entry = store.entry(on: day)
        flow = entry.flow
        isOvulation = store.isOvulation(day)
        if flow.isBleeding {
            fill = flow == .light ? .lightPeriod : .period
        } else if store.isPredictedPeriod(day) {
            fill = .predictedPeriod
        } else if store.isFertile(day) {
            fill = .fertile
        }
        dots = Dot.allCases.filter { Self.has($0, in: entry) }
    }

    init(isPeriod: Bool) {
        fill = isPeriod ? .period : .none
    }

    private static func has(_ dot: Dot, in entry: DayEntry) -> Bool {
        switch dot {
        case .mood: entry.mood != nil || entry.energy != nil
        case .body: !entry.symptoms.isEmpty || (entry.pain ?? 0) > 0
        case .fertility:
            entry.temperature != nil || entry.cervicalFluid != nil || entry.ovulationTest != nil
                || entry.pregnancyTest != nil
        case .other: !entry.notes.isEmpty || entry.intimacy != nil || entry.sleepHours != nil || entry.birthControlDone
        }
    }

    /// Whether two days next to each other belong to the same band.
    func joins(_ other: DayMark?) -> Bool {
        guard let other else { return false }
        let bleeding: [Fill] = [.period, .lightPeriod]
        return (bleeding.contains(fill) && bleeding.contains(other.fill)) ||
            (fill == .fertile && other.fill == .fertile)
    }

    /// What VoiceOver adds after the date.
    var spokenText: String {
        var parts: [String] = []
        switch fill {
        case .none: break
        case .period, .lightPeriod:
            parts.append(L10n["calendar.period"])
            if flow != .none { parts.append(flow.title) }
        case .predictedPeriod: parts.append(L10n["calendar.predicted"])
        case .fertile: parts.append(L10n["calendar.fertile"])
        }
        if flow == .spotting { parts.append(flow.title) }
        if isOvulation { parts.append(L10n["calendar.ovulation"]) }
        if !dots.isEmpty { parts.append(L10n["calendar.logged"]) }
        return parts.joined(separator: ", ")
    }
}

/// One month. Days in a row with the same meaning join into one band.
struct MonthGrid: View {
    let month: CalendarMonth
    let today: CalendarDay
    let selected: CalendarDay?
    let mark: (CalendarDay) -> DayMark
    let isEnabled: (CalendarDay) -> Bool
    let onTap: (CalendarDay) -> Void
    /// In the period picker every day is a switch.
    var isPicker = false

    static var firstWeekday: Int {
        Calendar.current.firstWeekday
    }

    /// Short weekday names in the picked language, starting on the local first day of the week.
    static func weekdayNames(firstWeekday: Int, locale: Locale) -> [(short: String, full: String)] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let short = calendar.shortStandaloneWeekdaySymbols
        let full = calendar.standaloneWeekdaySymbols
        return (0 ..< 7).map { offset in
            let index = (firstWeekday - 1 + offset) % 7
            return (short[index], full[index])
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(Self.weekdayNames(firstWeekday: Self.firstWeekday, locale: L10n.locale), id: \.full) { name in
                    Text(name.short)
                        .font(.caption)
                        .foregroundStyle(Palette.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(name.full)
                }
            }
            ForEach(Array(month.weeks(firstWeekday: Self.firstWeekday).enumerated()), id: \.offset) { _, week in
                HStack(spacing: 0) {
                    ForEach(0 ..< 7, id: \.self) { column in
                        if let day = week[column] {
                            cell(
                                day,
                                before: column > 0 ? week[column - 1] : nil,
                                after: column < 6 ? week[column + 1] : nil
                            )
                        } else {
                            Color.clear.frame(maxWidth: .infinity, minHeight: 46)
                        }
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func cell(_ day: CalendarDay, before: CalendarDay?, after: CalendarDay?) -> some View {
        let mark = mark(day)
        let words = [day == today ? L10n["tab.today"] : "", day.longText, mark.spokenText]
        let isOn = isPicker ? mark.fill == .period : day == selected
        return Button {
            onTap(day)
        } label: {
            DayCell(
                number: day.components.day,
                mark: mark,
                isToday: day == today,
                isSelected: day == selected,
                joinsLeft: mark.joins(before.map(self.mark)),
                joinsRight: mark.joins(after.map(self.mark))
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled(day))
        .opacity(isEnabled(day) ? 1 : 0.4)
        .accessibilityLabel(words.filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("Day_\(day.isoString)")
    }
}

/// A likely period day: an outline of dashes, so that it can't be taken for one that was logged.
struct PredictedShape: View {
    var cornerRadius: CGFloat = 15

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Palette.period.opacity(0.1))
            .strokeBorder(Palette.period, style: StrokeStyle(lineWidth: 1.5, dash: [3.5, 3]))
    }
}

struct DayCell: View {
    let number: Int
    let mark: DayMark
    let isToday: Bool
    let isSelected: Bool
    let joinsLeft: Bool
    let joinsRight: Bool

    var body: some View {
        VStack(spacing: 2) {
            Text("\(number)")
                .font(.system(.body, design: .rounded, weight: isToday ? .heavy : .regular))
                .monospacedDigit()
                .foregroundStyle(ink)
            if isToday {
                Capsule().fill(ink).frame(width: 16, height: 2.5)
            }
            HStack(spacing: 3) {
                if mark.flow == .spotting {
                    Circle().strokeBorder(Palette.period, lineWidth: 1.5).frame(width: 6, height: 6)
                }
                ForEach(mark.dots) { dot in
                    Circle().fill(mark.fill == .period ? Palette.onTint : dot.color).frame(width: 5, height: 5)
                }
            }
            .frame(height: 6)
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .background { background }
        .overlay {
            if mark.isOvulation {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(Palette.fertileText, lineWidth: 2)
                    .padding(3)
            }
            if isSelected {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Palette.ink, lineWidth: 2)
                    // On a filled day the outline needs a gap to be seen.
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Palette.paper, lineWidth: mark.fill == .period ? 1.5 : 0)
                            .padding(2)
                    )
            }
        }
        .contentShape(.rect)
    }

    private var ink: Color {
        mark.fill == .period ? Palette.onTint : Palette.ink
    }

    private var bandShape: UnevenRoundedRectangle {
        let left: CGFloat = joinsLeft ? 0 : 20
        let right: CGFloat = joinsRight ? 0 : 20
        return UnevenRoundedRectangle(
            topLeadingRadius: left,
            bottomLeadingRadius: left,
            bottomTrailingRadius: right,
            topTrailingRadius: right,
            style: .continuous
        )
    }

    private var background: some View {
        Group {
            switch mark.fill {
            case .none: Color.clear
            case .period: bandShape.fill(Palette.period)
            case .lightPeriod: bandShape.fill(Palette.period.opacity(0.38))
            case .predictedPeriod: PredictedShape().padding(.horizontal, 2)
            case .fertile: bandShape.fill(Palette.fertile.opacity(0.24))
            }
        }
        .padding(.vertical, 2)
        .padding(.leading, joinsLeft ? 0 : 2)
        .padding(.trailing, joinsRight ? 0 : 2)
    }
}

/// Month name with arrows on both sides.
struct MonthHeader: View {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Binding var month: CalendarMonth
    /// No later month can be reached.
    var last: CalendarMonth?

    var body: some View {
        HStack {
            arrow("chevron.left", L10n["calendar.previous_month"], id: "Calendar_Previous", by: -1)
            Spacer()
            Text(month.title)
                .font(.title3.bold())
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .contentTransition(.opacity)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("Calendar_Month")
            Spacer()
            arrow("chevron.right", L10n["calendar.next_month"], id: "Calendar_Next", by: 1)
                .disabled(last.map { month >= $0 } ?? false)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func arrow(_ icon: String, _ label: String, id: String, by step: Int) -> some View {
        Button {
            withAnimation(reducesMotion ? nil : .snappy) { month = month.adding(step) }
        } label: {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}
