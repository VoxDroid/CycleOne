//
//  ReminderViews.swift
//  CycleOne
//

import SwiftUI

struct ReminderSettingsView: View {
    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var isDenied: Bool

    init(isDenied: Bool = false) {
        _isDenied = State(initialValue: isDenied)
    }

    var body: some View {
        Form {
            Group {
                if isDenied {
                    Section {
                        Text(L10n["reminders.denied"])
                            .foregroundStyle(Palette.danger)
                            .accessibilityIdentifier("Reminders_Denied")
                        Button(L10n["reminders.open_settings"], action: openSystemSettings)
                            .accessibilityIdentifier("Reminders_OpenSettings")
                    }
                }
                Section {
                    toggle("reminders.before_period", \.beforePeriod, id: "Reminders_Period")
                    if settings.reminders.beforePeriod {
                        Picker(L10n["reminders.days_before"], selection: $settings.reminders.daysBeforePeriod) {
                            ForEach(ReminderSettings.dayChoices, id: \.self) { Text(L10n.days($0)).tag($0) }
                        }
                        .accessibilityIdentifier("Reminders_DaysBefore")
                    }
                    if store.showsFertility {
                        toggle("reminders.before_fertile", \.beforeFertileWindow, id: "Reminders_Fertile")
                    }
                    toggle("reminders.when_late", \.whenLate, id: "Reminders_Late")
                    TimeRow(title: L10n["reminders.time"], minutes: $settings.reminders.minutes)
                        .accessibilityIdentifier("Reminders_Time")
                } footer: {
                    if !settings.showsPredictions {
                        FooterText(L10n["reminders.need_predictions"])
                    }
                }
                Section {
                    toggle("reminders.daily_log", \.dailyLog, id: "Reminders_Log")
                    if settings.reminders.dailyLog {
                        TimeRow(title: L10n["reminders.time"], minutes: $settings.reminders.dailyLogMinutes)
                            .accessibilityIdentifier("Reminders_LogTime")
                    }
                }
                Section {
                    Toggle(L10n["reminders.discreet"], isOn: $settings.reminders.isDiscreet)
                        .accessibilityIdentifier("Reminders_Discreet")
                } footer: {
                    FooterText(L10n["reminders.discreet_help"])
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("settings.reminders")
        // The answer can change in the phone's settings while this page is open.
        .task(id: scenePhase) { isDenied = await !store.mayNotify() }
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
    }

    private func toggle(_ key: String, _ value: WritableKeyPath<ReminderSettings, Bool>, id: String) -> some View {
        Toggle(L10n[key], isOn: Binding(
            get: { settings.reminders[keyPath: value] },
            set: { isOn in
                settings.reminders[keyPath: value] = isOn
                if isOn { askForPermission() }
            }
        ))
        .accessibilityIdentifier(id)
    }

    private func askForPermission() {
        Task { isDenied = await !store.requestNotificationPermission() }
    }
}

/// A time of day, stored as minutes after midnight.
struct TimeRow: View {
    let title: String
    @Binding var minutes: Int

    var body: some View {
        DatePicker(
            title,
            selection: Binding(get: { Self.date(from: minutes) }, set: { minutes = Self.minutes(from: $0) }),
            displayedComponents: .hourAndMinute
        )
        .environment(\.locale, L10n.locale)
    }

    static func date(from minutes: Int) -> Date {
        Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
    }

    static func minutes(from date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}

struct MedicationSettingsView: View {
    @EnvironmentObject private var store: CycleStore
    @State private var edited: MedicationItem?

    var body: some View {
        Form {
            Group {
                Section {
                    ForEach(store.medications) { medication in
                        Button { edited = medication } label: {
                            LabeledContent(medication.name, value: Self.time(of: medication))
                        }
                        .foregroundStyle(Palette.ink)
                        .accessibilityIdentifier("MedicationRow_\(medication.name)")
                    }
                    .onDelete { offsets in
                        offsets.map { store.medications[$0].id }.forEach(store.removeMedication)
                    }
                    Button {
                        edited = MedicationItem(id: UUID(), name: "")
                    } label: {
                        Label(L10n["medication.add"], systemImage: "plus")
                    }
                    .accessibilityIdentifier("Medication_Add")
                } footer: {
                    FooterText(L10n["medication.help"])
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("section.medications")
        .sheet(item: $edited) { MedicationEditor(item: $0) }
    }

    static func time(of medication: MedicationItem) -> String {
        medication.isReminderOn
            ? TimeRow.date(from: medication.hour * 60 + medication.minute)
            .formatted(.dateTime.hour().minute().locale(L10n.locale))
            : L10n["medication.no_reminder"]
    }
}

struct MedicationEditor: View {
    @EnvironmentObject private var store: CycleStore
    @Environment(\.dismiss) private var dismiss
    @State var item: MedicationItem

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        TextField(L10n["medication.name"], text: $item.name)
                            .accessibilityIdentifier("Medication_Name")
                        TextField(L10n["medication.detail"], text: $item.detail)
                            .accessibilityIdentifier("Medication_Detail")
                    }
                    Section {
                        Toggle(L10n["medication.remind"], isOn: $item.isReminderOn)
                            .accessibilityIdentifier("Medication_Remind")
                        if item.isReminderOn {
                            TimeRow(title: L10n["reminders.time"], minutes: Binding(
                                get: { item.hour * 60 + item.minute },
                                set: { (item.hour, item.minute) = ($0 / 60, $0 % 60) }
                            ))
                        }
                    }
                }
                .listRowBackground(Palette.surface)
            }
            .settingsPage("section.medications")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n["common.cancel"]) { dismiss() }
                        .accessibilityIdentifier("Medication_Cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n["common.save"], action: save)
                        .disabled(item.name.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("Medication_Save")
                }
            }
        }
    }

    private func save() {
        store.saveMedication(item)
        if item.isReminderOn {
            Task { _ = await store.requestNotificationPermission() }
        }
        dismiss()
    }
}
