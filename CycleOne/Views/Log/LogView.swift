//
//  LogView.swift
//  CycleOne
//

import SwiftUI

/// Everything about one day. It saves by itself when it closes, and when it moves on to another day.
struct LogView: View {
    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    /// The day as it was when it was opened. Only what differs from it gets saved.
    @State private var original: DayEntry
    @State private var entry: DayEntry
    /// Parts brought in for this visit, although they're switched off in Settings.
    @State private var added: Set<LogSection>
    @State private var isConfirmingDelete: Bool
    @State private var hasFailed: Bool

    init(day: CalendarDay, in store: CycleStore) {
        let entry = store.entry(on: day)
        _original = State(initialValue: entry)
        _entry = State(initialValue: entry)
        _added = State(initialValue: [])
        _isConfirmingDelete = State(initialValue: false)
        _hasFailed = State(initialValue: false)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    ForEach(LogSection.allCases.filter(isShown)) { section in
                        LogSectionView(section: section, entry: $entry)
                    }
                    if !store.medications.isEmpty {
                        MedicationChecklist(day: entry.day)
                    }
                    more
                    if store.entries[entry.day] != nil {
                        Button(L10n["log.delete"], role: .destructive) { isConfirmingDelete = true }
                            .foregroundStyle(Palette.danger)
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("Log_DeleteButton")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 40)
                .readableWidth()
                // Fields that hold their own text start over with each day.
                .id(entry.day)
            }
            .scrollDismissesKeyboard(.interactively)
            .paperBackground()
            .navigationTitle(entry.day.shortText)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    dayButton("chevron.left", "log.previous_day", -1, id: "Log_Previous")
                    dayButton("chevron.right", "log.next_day", 1, id: "Log_Next")
                        .disabled(entry.day >= store.today)
                }
                ToolbarItem(placement: .principal) { DayTitle(day: entry.day, today: store.today) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n["common.done"]) { if save() { dismiss() } }
                        .accessibilityIdentifier("Log_DoneButton")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L10n["common.done"]) { KeyboardCloser.close() }
                        .accessibilityIdentifier("Log_CloseKeyboard")
                }
            }
            .alert(L10n["log.delete_title"], isPresented: $isConfirmingDelete) {
                Button(L10n["common.delete"], role: .destructive, action: deleteLog)
                Button(L10n["common.cancel"], role: .cancel) {}
            } message: {
                Text(L10n["log.delete_message"])
            }
            .saveFailedAlert($hasFailed) { if save() { dismiss() } }
        }
        .onDisappear { store.save(changedEntry) }
        .onChange(of: scenePhase) { _, phase in
            // The app can be closed for good from the background, so what's typed is stored now.
            if phase == .background { _ = save() }
        }
    }

    private func dayButton(_ icon: String, _ label: String, _ step: Int, id: String) -> some View {
        Button(L10n[label], systemImage: icon) { move(to: entry.day + step) }
            .accessibilityIdentifier(id)
    }

    /// Parts that aren't shown, one press away, so nobody has to find the switch in Settings first.
    @ViewBuilder
    private var more: some View {
        let hidden = LogSection.optional.filter { !isShown($0) }
        if !hidden.isEmpty {
            Panel(L10n["log.more"]) {
                TileGrid {
                    ForEach(hidden) { section in
                        IconTile(title: section.title, icon: section.icon, tint: section.tint, isOn: false) {
                            withAnimation(reducesMotion ? nil : .snappy) { _ = added.insert(section) }
                        }
                        .accessibilityIdentifier("Log_Show_\(section.rawValue)")
                    }
                }
                .padding(14)
            }
        }
    }

    /// Decided by what the day held when it was opened, so a part doesn't vanish while someone empties it.
    private func isShown(_ section: LogSection) -> Bool {
        if section == .birthControl {
            // An injection can come early, so there's always a place to log it.
            let isOpen = store.birthControl.map { $0.method == .injection && entry.day > $0.start } == true
            return original.birthControlDone || isOpen || store.birthControlStep(on: entry.day) != nil
        }
        return settings.visibleSections.contains(section) || added.contains(section) || section.hasValue(in: original)
    }

    private var changedEntry: DayEntry {
        store.entry(on: entry.day).applying(changesFrom: original, to: entry)
    }

    private func save() -> Bool {
        guard store.save(changedEntry) else {
            store.trouble = nil
            hasFailed = true
            return false
        }
        original = store.entry(on: entry.day)
        entry = original
        return true
    }

    private func move(to day: CalendarDay) {
        guard save() else { return }
        original = store.entry(on: day)
        entry = original
    }

    private func deleteLog() {
        store.delete(entry.day)
        original = DayEntry(day: entry.day)
        entry = original
        dismiss()
    }
}

/// "Today" or the weekday over the date.
private struct DayTitle: View {
    let day: CalendarDay
    let today: CalendarDay

    var body: some View {
        VStack(spacing: 0) {
            Text(day == today ? L10n["tab.today"] : day.weekdayText)
                .font(.headline)
                .foregroundStyle(Palette.ink)
            Text(day.shortText)
                .font(.caption)
                .foregroundStyle(Palette.inkSoft)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.longText)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("Log_Title")
    }
}

enum KeyboardCloser {
    static func close() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

extension LogSection {
    func hasValue(in entry: DayEntry) -> Bool {
        switch self {
        case .flow: true
        case .pain: entry.pain != nil
        case .mood: entry.mood != nil
        case .energy: entry.energy != nil
        case .symptoms: !entry.symptoms.isEmpty
        case .birthControl: entry.birthControlDone
        case .temperature: entry.temperature != nil
        case .cervicalFluid: entry.cervicalFluid != nil
        case .ovulationTest: entry.ovulationTest != nil
        case .pregnancyTest: entry.pregnancyTest != nil
        case .intimacy: entry.intimacy != nil
        case .sleep: entry.sleepHours != nil
        case .notes: !entry.notes.isEmpty
        }
    }
}

struct LogSectionView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: CycleStore
    let section: LogSection
    @Binding var entry: DayEntry

    var body: some View {
        Panel(section.title, detail: detail) {
            content
                .padding(14)
                // Says "Ovulation test" before "Negative", which other parts have as well.
                .accessibilityElement(children: .contain)
                .accessibilityLabel(section.title)
        }
    }

    /// What the scale and the stepper stand on, next to the title. The tiles show it themselves.
    private var detail: String? {
        switch section {
        case .pain: PainScale.description(of: entry.pain)
        case .notes: entry.notes.count > DayEntry.notesLimit - 100
            ? "\(entry.notes.count)/\(DayEntry.notesLimit)"
            : nil
        default: nil
        }
    }

    @ViewBuilder
    private var content: some View {
        switch section {
        case .flow:
            FlowPicker(selection: $entry.answeredFlow)
        case .mood:
            ChoiceTiles(
                values: Mood.allCases,
                selection: $entry.mood,
                title: \.title,
                identifier: { "Mood_\($0.key)" },
                isOneRow: true
            )
        case .energy:
            tiles(EnergyLevel.allCases, $entry.energy, \.title) { "Energy_\($0.key)" }
        case .pain:
            PainScale(pain: $entry.pain)
        case .symptoms:
            SymptomPicker(selection: $entry.symptoms)
        case .birthControl:
            Toggle(birthControlTitle, isOn: $entry.birthControlDone)
                .accessibilityIdentifier("Log_BirthControl")
        case .cervicalFluid:
            tiles(CervicalFluid.allCases, $entry.cervicalFluid, \.title) { "Fluid_\($0.key)" }
        case .ovulationTest:
            tiles(OvulationTest.allCases, $entry.ovulationTest, \.title) { "Test_\($0.key)" }
        case .temperature:
            TemperatureField(
                celsius: $entry.temperature,
                isIgnored: $entry.ignoresTemperature,
                unit: settings.temperatureUnit
            )
        case .pregnancyTest:
            tiles(PregnancyTest.allCases, $entry.pregnancyTest, \.title) { "Pregnancy_\($0.key)" }
        case .intimacy:
            tiles(Intimacy.allCases, $entry.intimacy, \.title) { "Intimacy_\($0.key)" }
        case .sleep:
            SleepStepper(hours: $entry.sleepHours)
        case .notes:
            NotesField(notes: $entry.notes)
        }
    }

    private func tiles<Value: Identifiable & Equatable & Illustrated>(
        _ values: [Value],
        _ selection: Binding<Value?>,
        _ title: @escaping (Value) -> String,
        identifier: @escaping (Value) -> String
    ) -> some View {
        ChoiceTiles(
            values: values,
            selection: selection,
            title: title,
            identifier: identifier,
            isOneRow: values.count > 2
        )
    }

    private var birthControlTitle: String {
        store.birthControlStep(on: entry.day)?.title ?? store.birthControl?.method.title ?? section.title
    }
}
