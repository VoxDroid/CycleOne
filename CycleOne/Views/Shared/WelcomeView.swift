//
//  WelcomeView.swift
//  CycleOne
//

import SwiftUI

/// The first minute with the app: what it is, then the few answers that make the first estimate possible.
struct WelcomeView: View {
    enum Step: Int, CaseIterable {
        case hello
        case situation
        case lastPeriod
        case fertility
    }

    /// Pages from Settings that open on top. The first two bring in a log that already exists.
    enum Source: String, Identifiable {
        case backup
        case otherApp
        case birthControl

        var id: String {
            rawValue
        }
    }

    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @AccessibilityFocusState private var isTitleFocused: Bool
    @State private var step: Step
    @State private var situation: LifeSituation
    @State private var month: CalendarMonth
    @State private var firstDay: CalendarDay?
    @State private var source: Source?

    init() {
        _step = State(initialValue: .hello)
        _situation = State(initialValue: .tracking)
        _month = State(initialValue: CalendarMonth(containing: .today))
        _firstDay = State(initialValue: nil)
        _source = State(initialValue: nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            if step != .hello {
                WelcomeProgress(steps: Self.steps(for: situation), step: step, back: back)
            }
            ScrollView {
                Group {
                    switch step {
                    case .hello: hello
                    case .situation: situations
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
        .background(Palette.paper.ignoresSafeArea())
        .sheet(item: $source, onDismiss: finishIfFilled) { source in
            NavigationStack {
                Group {
                    switch source {
                    case .backup: BackupView()
                    case .otherApp: ImportView()
                    case .birthControl: BirthControlView()
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L10n["common.done"]) { self.source = nil }
                            .accessibilityIdentifier("Welcome_SourceDone")
                    }
                }
            }
        }
    }

    // MARK: - Steps

    /// The questions someone gets, which depend on what they use the app for.
    static func steps(for situation: LifeSituation) -> [Step] {
        switch situation {
        case .tracking, .conceiving, .perimenopause: Step.allCases
        case .pregnant: [.hello, .situation, .lastPeriod]
        case .postpartum, .noPeriods: [.hello, .situation]
        }
    }

    private var isLastStep: Bool {
        Self.steps(for: situation).last == step
    }

    private var hello: some View {
        VStack(alignment: .leading, spacing: 20) {
            CycleRing(
                model: RingModel(length: 28, periodLength: 5, fertileStart: 8, fertileEnd: 14, ovulation: 13),
                markedOffset: 10
            )
            .frame(maxWidth: 230)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            title("welcome.title")
            WelcomePoint(key: "welcome.point_private", icon: "settings.privacy")
            WelcomePoint(key: "welcome.point_free", icon: "settings.about")
            WelcomePoint(key: "welcome.point_estimates", icon: "settings.cycle")
            VStack(alignment: .leading, spacing: 0) {
                Button(L10n["welcome.have_backup"]) { source = .backup }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("Welcome_Restore")
                Button(L10n["welcome.other_app"]) { source = .otherApp }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("Welcome_Import")
            }
            .font(.body.weight(.semibold))
            .underline()
        }
    }

    private var situations: some View {
        VStack(alignment: .leading, spacing: 20) {
            title("welcome.situation")
            Panel {
                ForEach(LifeSituation.allCases) { option in
                    if option != LifeSituation.allCases.first { RowDivider() }
                    Button { situation = option } label: {
                        SituationRow(situation: option, isOn: option == situation).padding(14)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(option == situation ? .isSelected : [])
                    .accessibilityIdentifier("Situation_\(option.rawValue)")
                }
            }
            Text(L10n["welcome.situation_help"])
                .font(.footnote)
                .foregroundStyle(Palette.inkSoft)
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
                mark: { DayMark(isPeriod: periodDays.contains($0)) },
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
                RowDivider()
                Button { source = .birthControl } label: {
                    LabeledContent(
                        L10n["section.birth_control"],
                        value: store.birthControl?.method.title ?? L10n["birth_control.none"]
                    )
                    .padding(16)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.ink)
                .accessibilityIdentifier("Welcome_BirthControl")
            }
            Text(L10n["welcome.not_contraception"])
                .font(.callout.weight(.semibold))
                .foregroundStyle(Palette.ink)
        }
    }

    // MARK: - Parts

    private var buttons: some View {
        VStack(spacing: 10) {
            Button(L10n[isLastStep ? "welcome.start" : "common.continue"], action: advance)
                .buttonStyle(FilledButtonStyle())
                .disabled(step == .lastPeriod && firstDay == nil)
                .opacity(step == .lastPeriod && firstDay == nil ? 0.4 : 1)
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
            .accessibilityFocused($isTitleFocused)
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

    /// From the picked day for as long as periods usually last, but never past today.
    private var periodDays: [CalendarDay] {
        guard let firstDay else { return [] }
        return (0 ..< settings.cycleDefaults.periodLength).map { firstDay + $0 }.filter { $0 <= store.today }
    }

    // MARK: - Moving on

    private func advance() {
        if isLastStep {
            finish()
        } else {
            move(by: 1)
        }
    }

    private func back() {
        move(by: -1)
    }

    private func move(by offset: Int) {
        withAnimation(reducesMotion ? nil : .snappy) { step = Step(rawValue: step.rawValue + offset) ?? step }
        isTitleFocused = true
    }

    private func finish() {
        // When the days can't be saved, the questions stay open, so the answers aren't lost.
        guard store.setPeriodDays(Set(periodDays), in: periodDays) else { return }
        if situation != .tracking {
            let isPregnant = situation == .pregnant
            store.setSituation(
                situation,
                from: isPregnant ? firstDay ?? store.today : store.today,
                isDateKnown: !isPregnant || firstDay != nil
            )
        }
        if situation == .conceiving { settings.visibleSections.formUnion(LogSection.fertilitySigns) }
        store.forgetUndo()
        settings.hasSeenOnboarding = true
    }

    /// After a backup or an import there's nothing left to ask.
    private func finishIfFilled() {
        if !store.entries.isEmpty { settings.hasSeenOnboarding = true }
    }
}

/// The way back, and how many questions are left.
private struct WelcomeProgress: View {
    let steps: [WelcomeView.Step]
    let step: WelcomeView.Step
    let back: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Button(action: back) {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(L10n["common.back"])
            .accessibilityIdentifier("Welcome_Back")
            Spacer()
            ForEach(steps.dropFirst(), id: \.self) { item in
                Capsule()
                    .fill(item.rawValue <= step.rawValue ? Palette.period : Palette.hairline)
                    .frame(width: 28, height: 5)
            }
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 12)
    }
}

private struct WelcomePoint: View {
    let key: String
    let icon: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            HandIcon(name: icon, size: 28, accent: Palette.period)
            Text(L10n[key])
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
