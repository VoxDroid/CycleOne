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
        case predictedPeriod
        case fertile
    }

    var fill: Fill = .none
    var isOvulation = false
    /// 0 to 3 dots under the number of a period day.
    var flowDots = 0
    var hasOtherEntries = false

    init(day: CalendarDay, store: CycleStore) {
        let entry = store.entry(on: day)
        isOvulation = store.isOvulation(day)
        if entry.flow.isBleeding {
            fill = .period
            flowDots = entry.flow.intensity - 1
        } else if store.isPredictedPeriod(day) {
            fill = .predictedPeriod
        } else if store.isFertile(day) {
            fill = .fertile
        }
        var rest = entry
        rest.flow = .none
        hasOtherEntries = !rest.isEmpty || entry.flow == .spotting
    }

    init(isPeriod: Bool) {
        fill = isPeriod ? .period : .none
    }

    /// What VoiceOver adds after the date.
    var spokenText: String {
        var parts: [String] = []
        switch fill {
        case .none: break
        case .period: parts.append(L10n["calendar.period"])
        case .predictedPeriod: parts.append(L10n["calendar.predicted"])
        case .fertile: parts.append(L10n["calendar.fertile"])
        }
        if isOvulation { parts.append(L10n["calendar.ovulation"]) }
        if hasOtherEntries { parts.append(L10n["calendar.logged"]) }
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
        let joinsLeft = mark.fill != .none && before.map { self.mark($0).fill } == mark.fill
        let joinsRight = mark.fill != .none && after.map { self.mark($0).fill } == mark.fill
        return Button {
            onTap(day)
        } label: {
            DayCell(
                number: day.components.day,
                mark: mark,
                isToday: day == today,
                isSelected: day == selected,
                joinsLeft: joinsLeft,
                joinsRight: joinsRight
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled(day))
        .opacity(isEnabled(day) ? 1 : 0.4)
        .accessibilityLabel([day.longText, mark.spokenText].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(day == selected ? .isSelected : [])
        .accessibilityIdentifier("Day_\(day.isoString)")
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
                .font(.body.weight(isToday ? .bold : .regular))
                .monospacedDigit()
                .underline(isToday)
                .foregroundStyle(numberColor)
            HStack(spacing: 2) {
                ForEach(0 ..< mark.flowDots, id: \.self) { _ in
                    Circle().fill(Color.onAccent).frame(width: 4, height: 4)
                }
                if mark.hasOtherEntries {
                    Capsule()
                        .fill(mark.fill == .period ? Color.onAccent : Palette.inkSoft)
                        .frame(width: 8, height: 3)
                }
            }
            .frame(height: 5)
        }
        .frame(maxWidth: .infinity, minHeight: 46)
        .background { band }
        .overlay {
            if mark.isOvulation {
                Circle()
                    .strokeBorder(Palette.fertileText, lineWidth: 2)
                    .frame(width: 40, height: 40)
            }
            if isSelected {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Palette.ink, lineWidth: 2)
                    .padding(1)
            }
        }
        .contentShape(.rect)
    }

    private var numberColor: Color {
        mark.fill == .period ? .onAccent : Palette.ink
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

    private var band: some View {
        Group {
            switch mark.fill {
            case .none: Color.clear
            case .period: bandShape.fill(Palette.period)
            case .predictedPeriod: bandShape.fill(Palette.period.opacity(0.2))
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
            withAnimation(.snappy) { month = month.adding(step) }
        } label: {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}
