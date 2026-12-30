//
//  WelcomeView.swift
//  CycleOne
//

import SwiftUI

/// The first minute with the app: what it is, then the few answers that make the first estimate possible.
struct WelcomeView: View {
    enum Step: Int, CaseIterable {
        case hello
        case lastPeriod
        case fertility
    }

    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings
    @State var step = Step.hello
    @State private var month = CalendarMonth(containing: .today)
    @State private var firstDay: CalendarDay?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                Group {
                    switch step {
                    case .hello: hello
                    case .lastPeriod: lastPeriod
                    case .fertility: fertility
                    }
                }
                .padding(24)
                .readableWidth()
            }
            buttons
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .readableWidth()
        }
        .paperBackground()
        .accessibilityIdentifier("WelcomeRoot")
    }

    private var hello: some View {
        VStack(alignment: .leading, spacing: 24) {
            CycleRing(
                model: RingModel(length: 28, periodLength: 6, fertileStart: 9, fertileEnd: 15, ovulation: 14),
                markedOffset: 11
            )
            .frame(maxWidth: 260)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
            title("welcome.title")
            ForEach(["welcome.point_private", "welcome.point_free", "welcome.point_estimates"], id: \.self) { key in
                Text(L10n[key])
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var lastPeriod: some View {
        VStack(alignment: .leading, spacing: 20) {
            title("welcome.last_period")
            MonthHeader(month: $month, last: CalendarMonth(containing: store.today))
            MonthGrid(
                month: month,
                today: store.today,
                selected: firstDay,
                mark: { DayMark(isPeriod: isMarked($0)) },
                isEnabled: { $0 <= store.today },
                onTap: { firstDay = $0 }
            )
            Panel {
                stepper("settings.period_length", \.periodLength, CycleDefaults.periodLengthRange)
                RowDivider()
                stepper("settings.cycle_length", \.cycleLength, CycleDefaults.cycleLengthRange)
            }
            Text(L10n["welcome.not_sure"])
                .font(.footnote)
                .foregroundStyle(Palette.inkSoft)
        }
    }

    private var fertility: some View {
        VStack(alignment: .leading, spacing: 20) {
            title("welcome.fertility")
            Text(L10n["welcome.fertility_text"])
                .foregroundStyle(Palette.ink)
            Panel {
                Toggle(L10n["settings.fertility"], isOn: $settings.showsFertility)
                    .padding(16)
                    .accessibilityIdentifier("Welcome_Fertility")
            }
            Text(L10n["welcome.not_contraception"])
                .font(.callout.weight(.semibold))
                .foregroundStyle(Palette.ink)
        }
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            Button(L10n[step == .fertility ? "welcome.start" : "common.continue"], action: advance)
                .buttonStyle(FilledButtonStyle())
                .accessibilityIdentifier("Welcome_Next")
            if step == .lastPeriod {
                Button(L10n["welcome.skip"]) {
                    firstDay = nil
                    advance()
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier("Welcome_Skip")
            }
        }
    }

    private func title(_ key: String) -> some View {
        Text(L10n[key])
            .font(.largeTitle.bold())
            .foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func stepper(
        _ key: String,
        _ value: WritableKeyPath<CycleDefaults, Int>,
        _ range: ClosedRange<Int>
    ) -> some View {
        Stepper(
            value: Binding(
                get: { settings.cycleDefaults[keyPath: value] },
                set: { settings.cycleDefaults[keyPath: value] = $0 }
            ),
            in: range
        ) {
            LabeledContent(L10n[key], value: L10n.days(settings.cycleDefaults[keyPath: value]))
        }
        .padding(16)
    }

    private func isMarked(_ day: CalendarDay) -> Bool {
        periodDays.contains(day)
    }

    /// From the picked day for as long as periods usually last, but never past today.
    private var periodDays: [CalendarDay] {
        guard let firstDay else { return [] }
        return (0 ..< settings.cycleDefaults.periodLength).map { firstDay + $0 }.filter { $0 <= store.today }
    }

    private func advance() {
        if let next = Step(rawValue: step.rawValue + 1) {
            withAnimation(.snappy) { step = next }
        } else {
            store.setPeriodDays(Set(periodDays), in: periodDays)
            settings.hasSeenOnboarding = true
        }
    }
}
