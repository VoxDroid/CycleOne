//
//  BirthControlView.swift
//  CycleOne
//

import SwiftUI

/// The method in use, its rhythm and its reminder.
struct BirthControlView: View {
    @EnvironmentObject private var store: CycleStore
    @State private var plan: BirthControlPlan?
    @State private var isConfirmingStop: Bool
    @State private var isDenied: Bool

    init() {
        _plan = State(initialValue: nil)
        _isConfirmingStop = State(initialValue: false)
        _isDenied = State(initialValue: false)
    }

    private var shown: BirthControlPlan? {
        plan ?? store.birthControl
    }

    var body: some View {
        Form {
            Group {
                NotificationNotice(isDenied: isDenied)
                Section {
                    row(nil)
                    ForEach(BirthControlMethod.allCases) { row($0) }
                } footer: {
                    FooterText(L10n["birth_control.help"])
                }
                if let shown {
                    details(of: shown)
                }
                history
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("section.birth_control")
        .watchesNotifications($isDenied)
        .alert(L10n["birth_control.stop_title"], isPresented: $isConfirmingStop) {
            Button(L10n["birth_control.stop"], role: .destructive) { store.stopBirthControl() }
            Button(L10n["common.cancel"], role: .cancel) {}
        } message: {
            Text(L10n["birth_control.stop_message"])
        }
    }

    private func row(_ method: BirthControlMethod?) -> some View {
        let isOn = shown?.method == method
        return Button { pick(method) } label: {
            HStack {
                RowLabel(
                    title: method?.title ?? L10n["birth_control.none"],
                    icon: method?.icon ?? "mode.paused",
                    tint: Palette.mind
                )
                Spacer()
                Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.ink)
                    .opacity(isOn ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("Method_\(method?.rawValue ?? "none")")
    }

    private func pick(_ method: BirthControlMethod?) {
        guard shown?.method != method else { return }
        // Back to the saved one, with its own dates.
        plan = nil
        if let method, method != store.birthControl?.method {
            plan = BirthControlPlan(method: method, start: store.today)
        }
        isConfirmingStop = method == nil && store.birthControl != nil
    }

    private func details(of current: BirthControlPlan) -> some View {
        Section {
            DayPicker(
                title: L10n[Self.startKey(for: current.method)],
                day: edit(\.start, current),
                range: store.today - 4000 ... store.today
            )
            .accessibilityIdentifier("Method_Start")
            if !current.method.rhythms.isEmpty {
                Picker(L10n["birth_control.rhythm"], selection: edit(\.rhythm, current)) {
                    ForEach(current.method.rhythms, id: \.self) { rhythm in
                        Text(Self.rhythmText(rhythm, for: current.method)).tag(rhythm)
                    }
                }
                .accessibilityIdentifier("Method_Rhythm")
            }
            if !current.method.hasRoutine {
                Toggle(L10n["birth_control.set_replace"], isOn: Binding(
                    get: { current.replaceOn != nil },
                    set: { isOn in change(current) { $0.replaceOn = isOn ? store.today + 365 : nil } }
                ))
                .accessibilityIdentifier("Method_HasReplaceDay")
                if let day = current.replaceOn {
                    DayPicker(
                        title: L10n["birth_control.replace"],
                        day: Binding(get: { day }, set: { new in change(current) { $0.replaceOn = new } }),
                        range: store.today ... store.today + 5500
                    )
                    .accessibilityIdentifier("Method_ReplaceDay")
                }
            }
            if current.method.hasRoutine || current.replaceOn != nil {
                Toggle(L10n["medication.remind"], isOn: edit(\.isReminderOn, current))
                    .accessibilityIdentifier("Method_Remind")
                if current.isReminderOn {
                    TimeRow(title: L10n["reminders.time"], minutes: edit(\.minutes, current))
                }
            }
            if plan != nil {
                Button(L10n["common.save"]) { save(current) }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("Method_Save")
            }
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                if current.method == .pill { FooterText(L10n["birth_control.pill_help"]) }
                if current.method.isHormonal { FooterText(L10n["birth_control.hormonal_help"]) }
            }
        }
    }

    @ViewBuilder
    private var history: some View {
        let past = store.birthControlHistory.filter { $0.end != nil }
        if !past.isEmpty {
            Section {
                ForEach(past.reversed()) { plan in
                    LabeledContent(
                        plan.method.title,
                        value: L10n.format("common.range", plan.start.mediumText, (plan.end ?? plan.start).mediumText)
                    )
                }
            } header: {
                HeaderText(L10n["birth_control.earlier"])
            }
        }
    }

    // MARK: - Editing

    private func edit<Value>(
        _ field: WritableKeyPath<BirthControlPlan, Value>,
        _ current: BirthControlPlan
    ) -> Binding<Value> {
        Binding(get: { current[keyPath: field] }, set: { value in change(current) { $0[keyPath: field] = value } })
    }

    private func change(_ current: BirthControlPlan, _ edit: (inout BirthControlPlan) -> Void) {
        var changed = current
        edit(&changed)
        plan = changed
    }

    private func save(_ current: BirthControlPlan) {
        store.saveBirthControl(current)
        plan = nil
        if current.isReminderOn {
            Task { _ = await store.requestNotificationPermission() }
        }
    }

    static func startKey(for method: BirthControlMethod) -> String {
        switch method {
        case .pill: "birth_control.start_pack"
        case .patch: "birth_control.start_patch"
        case .ring: "birth_control.start_ring"
        case .injection: "birth_control.start_injection"
        case .implant, .hormonalIUD, .copperIUD: "birth_control.start_device"
        }
    }

    static func rhythmText(_ rhythm: Int, for method: BirthControlMethod) -> String {
        if method == .injection {
            return L10n.format("birth_control.every_weeks", rhythm)
        }
        return rhythm == BirthControlPlan.packLength
            ? L10n["birth_control.no_break"]
            : L10n.format("birth_control.with_break", rhythm, BirthControlPlan.packLength - rhythm)
    }
}
