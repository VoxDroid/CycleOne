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
    @AppStorage(AppLanguage.storageKey, store: .app) private var languageCode = AppLanguage.system.rawValue
    @State private var isConfirmingDelete = false
    @State private var isSuggestingWidget = false
    @Environment(\.dynamicTypeSize) private var typeSize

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
            .contentMargins(.bottom, 40, for: .scrollContent)
            .paperBackground()
            .navigationTitle(L10n["tab.settings"])
            .navigationBarTitleDisplayMode(.inline)
            .alert(L10n["settings.delete_title"], isPresented: $isConfirmingDelete) {
                Button(L10n["settings.delete_all"], role: .destructive, action: store.deleteEverything)
                Button(L10n["common.cancel"], role: .cancel) {}
            } message: {
                Text(L10n["settings.delete_message"])
            }
            .alert(L10n["settings.hide_widget_too"], isPresented: $isSuggestingWidget) {
                Button(L10n["settings.discreet_widget"]) { settings.hidesWidgetDetails = true }
                Button(L10n["settings.keep_widget"], role: .cancel) {}
            }
        }
        .accessibilityIdentifier("SettingsViewRoot")
    }

    private var tracking: some View {
        Section {
            link("settings.situation", "mode.cycle", id: "Settings_Situation", value: store.situation.title) {
                SituationView(isSheet: false)
            }
            link("settings.cycle", "settings.cycle", id: "Settings_Cycle") { CycleSettingsView() }
            link(
                "section.birth_control",
                "method.pill",
                id: "Settings_BirthControl",
                value: store.birthControl?.method.title
            ) { BirthControlView() }
            link("settings.sections", "settings.sections", id: "Settings_Sections") { SectionSettingsView() }
            link("settings.symptoms", "log.symptom", id: "Settings_Symptoms") { SymptomSettingsView() }
            link("section.medications", "log.pill", id: "Settings_Medications") { MedicationSettingsView() }
            link("settings.reminders", "settings.reminders", id: "Settings_Reminders") { ReminderSettingsView() }
        } header: {
            HeaderText(L10n["settings.tracking"])
        }
    }

    @ViewBuilder
    private var privacy: some View {
        Section {
            Toggle(isOn: Binding(
                get: { settings.usesAppLock },
                set: { isOn in
                    settings.usesAppLock = isOn
                    // Locking the app while the widget still says everything would be half a lock.
                    isSuggestingWidget = isOn && !settings.hidesWidgetDetails
                }
            )) {
                RowLabel(title: L10n["settings.app_lock"], icon: "settings.lock", tint: Palette.mind)
            }
            .disabled(!lock.isAvailable)
            .accessibilityIdentifier("Settings_AppLock")
        } header: {
            HeaderText(L10n["settings.privacy"])
        } footer: {
            FooterText(L10n[lock.isAvailable ? "settings.app_lock_help" : "settings.app_lock_unavailable"])
        }
        Section {
            Toggle(isOn: $settings.hidesWidgetDetails) {
                RowLabel(title: L10n["settings.discreet_widget"], icon: "settings.widget", tint: Palette.mind)
            }
            .accessibilityIdentifier("Settings_DiscreetWidget")
        }
    }

    private var appearance: some View {
        Section {
            Picker(selection: $theme.selectedTheme) {
                ForEach(AppTheme.allCases) { Text($0.title).tag($0) }
            } label: {
                RowLabel(title: L10n["settings.theme"], icon: "settings.theme", tint: Palette.mood)
            }
            .accessibilityIdentifier("Settings_Theme")
            Picker(selection: $languageCode) {
                ForEach(AppLanguage.allCases) { language in
                    Text(language.title).tag(language.rawValue)
                }
            } label: {
                RowLabel(title: L10n["settings.language"], icon: "settings.language", tint: Palette.mood)
            }
            .accessibilityIdentifier("Settings_Language")
            VStack(alignment: .leading, spacing: 14) {
                RowLabel(title: L10n["settings.accent"], icon: "settings.color", tint: Palette.mood)
                TileGrid(minimumWidth: 60) {
                    ForEach(AccentTheme.allCases) { accent in
                        AccentSwatch(accent: accent, isOn: theme.selectedAccent == accent) {
                            theme.selectedAccent = accent
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        } header: {
            HeaderText(L10n["settings.appearance"])
        }
    }

    private var data: some View {
        Section {
            link("backup.title", "settings.backup", id: "Settings_Backup", tint: Palette.digestion) { BackupView() }
            link("import.title", "settings.import", id: "Settings_Import", tint: Palette.digestion) { ImportView() }
            link("export.title", "settings.export", id: "Settings_Export", tint: Palette.digestion) { ExportView() }
            if !PersistenceController.keptFolders().isEmpty {
                link("recovery.kept", "action.history", id: "Settings_Kept", tint: Palette.digestion) {
                    KeptDatabasesView()
                }
            }
            Button { isConfirmingDelete = true } label: {
                HStack(spacing: 12) {
                    RowIcon(name: "settings.delete", tint: Palette.danger)
                    Text(L10n["settings.delete_all"]).foregroundStyle(Palette.danger)
                }
            }
            .accessibilityIdentifier("Settings_DeleteAll")
        } header: {
            HeaderText(L10n["settings.data"])
        }
    }

    private var about: some View {
        Section {
            link("help.title", "settings.help", id: "Settings_Help") { HelpView() }
            link("sources.title", "settings.sources", id: "Settings_Sources") { SourcesView() }
            link("settings.privacy_policy", "settings.privacy", id: "Settings_PrivacyPolicy") { PrivacyPolicyView() }
            link("about.title", "settings.about", id: "Settings_About") { AboutView() }
        } header: {
            HeaderText(L10n["settings.app"])
        }
    }

    private func link(
        _ key: String,
        _ icon: String,
        id: String,
        tint: Color = Palette.period,
        value: String? = nil,
        @ViewBuilder destination: @escaping () -> some View
    ) -> some View {
        NavigationLink(destination: destination) {
            // At the largest text sizes the value goes under the name, or both break in the middle of words.
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
            layout {
                RowLabel(title: L10n[key], icon: icon, tint: tint)
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                if let value {
                    Text(value)
                        .foregroundStyle(Palette.inkSoft)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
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
                    FooterText(L10n["common.estimate_note"])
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
                    HeaderText(L10n["settings.starting_values"])
                } footer: {
                    FooterText(L10n["settings.starting_values_help"])
                }
                Section {
                    stepper(
                        "settings.luteal_length",
                        \.lutealLength,
                        CycleDefaults.lutealLengthRange,
                        id: "Cycle_Luteal"
                    )
                } footer: {
                    FooterText(L10n["settings.luteal_help"])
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
                    ForEach(LogSection.optional) { section in
                        Toggle(isOn: Binding(
                            get: { settings.visibleSections.contains(section) },
                            set: { _ in settings.visibleSections.formSymmetricDifference([section]) }
                        )) {
                            RowLabel(title: section.title, icon: section.icon, tint: section.tint)
                        }
                        .accessibilityIdentifier("Section_\(section.rawValue)")
                    }
                } footer: {
                    FooterText(L10n["settings.sections_help"])
                }
                Section {
                    Picker(L10n["settings.temperature_unit"], selection: $settings.temperatureUnit) {
                        ForEach(TemperatureUnit.allCases) { Text($0.symbol).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("Section_Unit")
                } header: {
                    HeaderText(L10n["settings.temperature_unit"])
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
                    HeaderText(L10n["log.add_symptom"])
                }
                if !custom.isEmpty {
                    Section {
                        ForEach(custom) { symptom in
                            LabeledContent(symptom.name, value: symptom.category.title)
                                .foregroundStyle(Palette.ink)
                        }
                        .onDelete { offsets in
                            offsets.map { custom[$0].id }.forEach(store.removeSymptom)
                        }
                    } footer: {
                        FooterText(L10n["settings.symptoms_help"])
                    }
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("settings.symptoms")
    }

    private func add() {
        if store.addSymptom(named: name, category: category) != nil { name = "" }
    }
}
