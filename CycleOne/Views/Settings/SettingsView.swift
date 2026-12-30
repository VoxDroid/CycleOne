//
//  SettingsView.swift
//  CycleOne
//

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var theme: ThemeManager
    @EnvironmentObject private var lock: AppLock
    @AppStorage(AppLanguage.storageKey) private var languageCode = AppLanguage.system.rawValue
    @State private var isConfirmingDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    tracking
                    privacy
                    appearance
                    data
                    about
                }
                .listRowBackground(Palette.surface)
            }
            .scrollContentBackground(.hidden)
            .paperBackground()
            .navigationTitle(L10n["tab.settings"])
            .navigationBarTitleDisplayMode(.inline)
            .alert(L10n["settings.delete_title"], isPresented: $isConfirmingDelete) {
                Button(L10n["settings.delete_all"], role: .destructive, action: store.deleteEverything)
                Button(L10n["common.cancel"], role: .cancel) {}
            } message: {
                Text(L10n["settings.delete_message"])
            }
        }
        .accessibilityIdentifier("SettingsViewRoot")
    }

    private var tracking: some View {
        Section(L10n["settings.tracking"]) {
            link("settings.cycle", id: "Settings_Cycle") { CycleSettingsView() }
            link("settings.sections", id: "Settings_Sections") { SectionSettingsView() }
            link("settings.symptoms", id: "Settings_Symptoms") { SymptomSettingsView() }
            link("section.medications", id: "Settings_Medications") { MedicationSettingsView() }
            link("settings.reminders", id: "Settings_Reminders") { ReminderSettingsView() }
        }
    }

    private var privacy: some View {
        Section {
            Toggle(L10n["settings.app_lock"], isOn: $settings.usesAppLock)
                .disabled(!lock.isAvailable)
                .accessibilityIdentifier("Settings_AppLock")
            Toggle(L10n["settings.discreet_widget"], isOn: $settings.hidesWidgetDetails)
                .accessibilityIdentifier("Settings_DiscreetWidget")
        } header: {
            Text(L10n["settings.privacy"])
        } footer: {
            Text(L10n[lock.isAvailable ? "settings.app_lock_help" : "settings.app_lock_unavailable"])
        }
    }

    private var appearance: some View {
        Section(L10n["settings.appearance"]) {
            Picker(L10n["settings.theme"], selection: $theme.selectedTheme) {
                ForEach(AppTheme.allCases) { Text($0.title).tag($0) }
            }
            .accessibilityIdentifier("Settings_Theme")
            Picker(L10n["settings.language"], selection: $languageCode) {
                ForEach(AppLanguage.allCases) { language in
                    Text(language.title).tag(language.rawValue)
                }
            }
            .accessibilityIdentifier("Settings_Language")
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n["settings.accent"])
                WrapLayout(spacing: 16) {
                    ForEach(AccentTheme.allCases) { accent in
                        AccentSwatch(accent: accent, isOn: theme.selectedAccent == accent) {
                            theme.selectedAccent = accent
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var data: some View {
        Section(L10n["settings.data"]) {
            link("backup.title", id: "Settings_Backup") { BackupView() }
            link("export.title", id: "Settings_Export") { ExportView() }
            Button(L10n["settings.delete_all"], role: .destructive) { isConfirmingDelete = true }
                .accessibilityIdentifier("Settings_DeleteAll")
        }
    }

    private var about: some View {
        Section(L10n["settings.app"]) {
            link("help.title", id: "Settings_Help") { HelpView() }
            link("sources.title", id: "Settings_Sources") { SourcesView() }
            link("settings.privacy_policy", id: "Settings_PrivacyPolicy") { PrivacyPolicyView() }
            link("about.title", id: "Settings_About") { AboutView() }
        }
    }

    private func link(
        _ key: String,
        id: String,
        @ViewBuilder destination: @escaping () -> some View
    ) -> some View {
        NavigationLink(L10n[key], destination: destination)
            .accessibilityIdentifier(id)
    }
}

struct AccentSwatch: View {
    let accent: AccentTheme
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Circle()
                    .fill(accent.color)
                    .frame(width: 34, height: 34)
                    .padding(4)
                    .overlay {
                        if isOn { Circle().strokeBorder(Palette.ink, lineWidth: 2) }
                    }
                Text(accent.title)
                    .font(.caption)
                    .foregroundStyle(isOn ? Palette.ink : Palette.inkSoft)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("Settings_Accent_\(accent.rawValue)")
    }
}

struct CycleSettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Form {
            Group {
                Section {
                    Toggle(L10n["settings.predictions"], isOn: $settings.showsPredictions)
                        .accessibilityIdentifier("Cycle_Predictions")
                    if settings.showsPredictions {
                        Toggle(L10n["settings.fertility"], isOn: $settings.showsFertility)
                            .accessibilityIdentifier("Cycle_Fertility")
                    }
                } footer: {
                    Text(L10n["common.estimate_note"])
                }
                Section {
                    stepper("settings.cycle_length", \.cycleLength, CycleDefaults.cycleLengthRange, id: "Cycle_Length")
                    stepper(
                        "settings.period_length",
                        \.periodLength,
                        CycleDefaults.periodLengthRange,
                        id: "Cycle_Period"
                    )
                } header: {
                    Text(L10n["settings.starting_values"])
                } footer: {
                    Text(L10n["settings.starting_values_help"])
                }
                Section {
                    stepper(
                        "settings.luteal_length",
                        \.lutealLength,
                        CycleDefaults.lutealLengthRange,
                        id: "Cycle_Luteal"
                    )
                } footer: {
                    Text(L10n["settings.luteal_help"])
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("settings.cycle")
    }

    private func stepper(
        _ key: String,
        _ value: WritableKeyPath<CycleDefaults, Int>,
        _ range: ClosedRange<Int>,
        id: String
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
        .accessibilityIdentifier(id)
    }
}

struct SectionSettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Form {
            Group {
                Section {
                    ForEach(LogSection.allCases.filter { $0 != .flow }) { section in
                        Toggle(section.title, isOn: Binding(
                            get: { settings.visibleSections.contains(section) },
                            set: { _ in settings.visibleSections.formSymmetricDifference([section]) }
                        ))
                        .accessibilityIdentifier("Section_\(section.rawValue)")
                    }
                } footer: {
                    Text(L10n["settings.sections_help"])
                }
                Section {
                    Picker(L10n["settings.temperature_unit"], selection: $settings.temperatureUnit) {
                        ForEach(TemperatureUnit.allCases) { Text($0.symbol).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("Section_Unit")
                } header: {
                    Text(L10n["settings.temperature_unit"])
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("settings.sections")
    }
}

struct SymptomSettingsView: View {
    @EnvironmentObject private var store: CycleStore
    @State private var name = ""
    @State private var category = SymptomCategory.physical

    private var custom: [SymptomType] {
        store.symptomTypes.filter(\.isCustom)
    }

    var body: some View {
        Form {
            Group {
                Section {
                    TextField(L10n["log.symptom_name"], text: $name)
                        .accessibilityIdentifier("Symptom_Name")
                    Picker(L10n["settings.symptom_group"], selection: $category) {
                        ForEach(SymptomCategory.allCases) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("Symptom_Category")
                    Button(L10n["common.add"], action: add)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("Symptom_Add")
                } header: {
                    Text(L10n["log.add_symptom"])
                }
                if !custom.isEmpty {
                    Section {
                        ForEach(custom) { symptom in
                            LabeledContent(symptom.name, value: symptom.category.title)
                        }
                        .onDelete { offsets in
                            offsets.map { custom[$0].id }.forEach(store.removeSymptom)
                        }
                    } footer: {
                        Text(L10n["settings.symptoms_help"])
                    }
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("settings.symptoms")
    }

    private func add() {
        store.addSymptom(named: name, category: category)
        name = ""
    }
}

extension View {
    /// The look shared by every page under Settings.
    func settingsPage(_ titleKey: String) -> some View {
        scrollContentBackground(.hidden)
            .paperBackground()
            .navigationTitle(L10n[titleKey])
            .navigationBarTitleDisplayMode(.inline)
    }
}
