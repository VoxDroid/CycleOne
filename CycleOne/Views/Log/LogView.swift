//
//  LogView.swift
//  CycleOne
//

import SwiftUI

/// Everything about one day. It saves by itself when it closes.
struct LogView: View {
    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var entry: DayEntry
    @State private var isConfirmingDelete = false

    init(entry: DayEntry) {
        _entry = State(initialValue: entry)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 26) {
                    ForEach(LogSection.allCases.filter(isShown)) { section in
                        LogSectionView(section: section, entry: $entry)
                    }
                    if !store.medications.isEmpty {
                        MedicationChecklist(day: entry.day)
                    }
                    if store.entries[entry.day] != nil {
                        Button(L10n["log.delete"], role: .destructive) { isConfirmingDelete = true }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("Log_DeleteButton")
                    }
                }
                .padding(20)
                .readableWidth()
            }
            .scrollDismissesKeyboard(.interactively)
            .paperBackground()
            .navigationTitle(entry.day.longText)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n["common.done"]) { dismiss() }
                        .accessibilityIdentifier("Log_DoneButton")
                }
            }
            .alert(L10n["log.delete_title"], isPresented: $isConfirmingDelete) {
                Button(L10n["common.delete"], role: .destructive, action: deleteLog)
                Button(L10n["common.cancel"], role: .cancel) {}
            } message: {
                Text(L10n["log.delete_message"])
            }
        }
        .onDisappear { store.save(entry) }
        .onChange(of: scenePhase) { _, phase in
            // The app can be closed for good from the background, so what's typed is stored now.
            if phase == .background { store.save(entry) }
        }
    }

    /// Sections with something in them stay visible after they're switched off.
    private func isShown(_ section: LogSection) -> Bool {
        settings.visibleSections.contains(section) || section.hasValue(in: entry)
    }

    private func deleteLog() {
        entry = DayEntry(day: entry.day)
        store.save(entry)
        dismiss()
    }
}

extension LogSection {
    func hasValue(in entry: DayEntry) -> Bool {
        switch self {
        case .flow: true
        case .pain: entry.pain > 0
        case .mood: entry.mood != nil
        case .energy: entry.energy != nil
        case .symptoms: !entry.symptoms.isEmpty
        case .temperature: entry.temperature != nil
        case .cervicalFluid: entry.cervicalFluid != nil
        case .ovulationTest: entry.ovulationTest != nil
        case .intimacy: entry.intimacy != nil
        case .sleep: entry.sleepHours != nil
        case .notes: !entry.notes.isEmpty
        }
    }
}

struct LogSectionView: View {
    @EnvironmentObject private var settings: AppSettings
    let section: LogSection
    @Binding var entry: DayEntry

    var body: some View {
        Panel(section.title) {
            content.padding(section == .flow ? 8 : 16)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch section {
        case .flow:
            FlowPicker(selection: $entry.flow)
        case .pain:
            PainSlider(pain: $entry.pain)
        case .mood:
            ChoiceChips(values: Mood.allCases, selection: $entry.mood, title: \.title) { "Mood_\($0.key)" }
        case .energy:
            ChoiceChips(values: EnergyLevel.allCases, selection: $entry.energy, title: \.title) { "Energy_\($0.key)" }
        case .symptoms:
            SymptomPicker(selection: $entry.symptoms)
        case .temperature:
            TemperatureField(celsius: $entry.temperature, unit: settings.temperatureUnit)
        case .cervicalFluid:
            ChoiceChips(values: CervicalFluid.allCases, selection: $entry.cervicalFluid, title: \.title) {
                "Fluid_\($0.key)"
            }
        case .ovulationTest:
            ChoiceChips(values: OvulationTest.allCases, selection: $entry.ovulationTest, title: \.title) {
                "Test_\($0.key)"
            }
        case .intimacy:
            ChoiceChips(values: Intimacy.allCases, selection: $entry.intimacy, title: \.title) { "Intimacy_\($0.key)" }
        case .sleep:
            SleepStepper(hours: $entry.sleepHours)
        case .notes:
            NotesField(notes: $entry.notes)
        }
    }
}

struct PainSlider: View {
    @Binding var pain: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Self.description(of: pain))
                .foregroundStyle(Palette.ink)
            Slider(
                value: Binding(get: { Double(pain) }, set: { pain = Int($0.rounded()) }),
                in: 0 ... 10,
                step: 1
            )
            .accessibilityLabel(LogSection.pain.title)
            .accessibilityValue(Self.description(of: pain))
            .accessibilityIdentifier("Log_PainSlider")
        }
    }

    /// The usual reading of the 0 to 10 scale: 1–3 mild, 4–6 moderate, 7–10 severe.
    static func description(of pain: Int) -> String {
        switch pain {
        case 0: L10n["pain.none"]
        case 1 ... 3: L10n.format("pain.mild", pain)
        case 4 ... 6: L10n.format("pain.moderate", pain)
        default: L10n.format("pain.severe", pain)
        }
    }
}

struct TemperatureField: View {
    @Binding var celsius: Double?
    let unit: TemperatureUnit
    @State private var text: String

    init(celsius: Binding<Double?>, unit: TemperatureUnit) {
        _celsius = celsius
        self.unit = unit
        _text = State(initialValue: celsius.wrappedValue
            .map { L10n.number(unit.value(fromCelsius: $0), decimals: 2) } ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField(L10n["log.temperature_placeholder"], text: $text)
                    .keyboardType(.decimalPad)
                    .accessibilityLabel(LogSection.temperature.title)
                    .accessibilityIdentifier("Log_Temperature")
                Text(unit.symbol)
                    .foregroundStyle(Palette.inkSoft)
            }
            if !text.isEmpty, celsius == nil {
                Text(L10n["log.temperature_invalid"])
                    .font(.footnote)
                    .foregroundStyle(Palette.period)
            } else {
                Text(L10n["log.temperature_hint"])
                    .font(.footnote)
                    .foregroundStyle(Palette.inkSoft)
            }
        }
        .onChange(of: text) { _, newText in celsius = unit.parse(newText) }
    }
}

struct SleepStepper: View {
    @Binding var hours: Double?

    var body: some View {
        Stepper {
            Text(hours.map { L10n.format("log.sleep_hours", L10n.number($0)) } ?? L10n["log.not_logged"])
                .foregroundStyle(hours == nil ? Palette.inkSoft : Palette.ink)
        } onIncrement: {
            hours = Self.changed(hours, by: 0.5)
        } onDecrement: {
            hours = Self.changed(hours, by: -0.5)
        }
        .accessibilityIdentifier("Log_Sleep")
    }

    /// Starts from 7 hours and goes back to "not logged" at the bottom.
    static func changed(_ hours: Double?, by step: Double) -> Double? {
        guard let hours else { return 7 }
        let next = min(hours + step, 16)
        return next <= 0 ? nil : next
    }
}

struct NotesField: View {
    @Binding var notes: String

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            TextField(L10n["log.notes_placeholder"], text: $notes, axis: .vertical)
                .lineLimit(3 ... 10)
                .accessibilityIdentifier("Log_Notes")
                .onChange(of: notes) { _, text in
                    notes = String(text.prefix(DayEntry.notesLimit))
                }
            if notes.count > DayEntry.notesLimit - 100 {
                Text("\(notes.count)/\(DayEntry.notesLimit)")
                    .font(.caption)
                    .foregroundStyle(Palette.inkSoft)
            }
        }
    }
}
