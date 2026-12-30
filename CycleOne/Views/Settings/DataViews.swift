//
//  DataViews.swift
//  CycleOne
//

import Combine
import SwiftUI
import UniformTypeIdentifiers

struct ExportView: View {
    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings
    @State private var sharesFertility = false

    var body: some View {
        Form {
            Group {
                Section {
                    if let url = Self.csvFile(for: store) {
                        ShareLink(item: url) {
                            Label(L10n["export.csv"], systemImage: "tablecells")
                        }
                        .accessibilityIdentifier("Export_CSV")
                    }
                } footer: {
                    Text(L10n["export.csv_help"])
                }
                if store.forecast.next != nil {
                    Section {
                        if settings.showsFertility {
                            Toggle(L10n["export.include_fertile"], isOn: $sharesFertility)
                                .accessibilityIdentifier("Export_Fertile")
                        }
                        if let url = Self.calendarFile(for: store, includesFertility: sharesFertility) {
                            ShareLink(item: url) {
                                Label(L10n["export.calendar"], systemImage: "calendar.badge.plus")
                            }
                            .accessibilityIdentifier("Export_Calendar")
                        }
                    } footer: {
                        Text(L10n["export.calendar_help"])
                    }
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("export.title")
    }

    static func csvFile(for store: CycleStore) -> URL? {
        try? ExportService.write(ExportService.csv(from: store), name: "CycleOne \(store.today.isoString).csv")
    }

    static func calendarFile(for store: CycleStore, includesFertility: Bool) -> URL? {
        try? ExportService.write(
            ExportService.calendar(from: store, includesFertility: includesFertility),
            name: "CycleOne.ics"
        )
    }
}

/// What someone is in the middle of on the backup page.
final class BackupModel: ObservableObject {
    @Published var password = "" { didSet { backupURL = nil } }
    @Published var repeated = ""
    @Published private(set) var backupURL: URL?
    @Published private(set) var pickedFile: Data?
    @Published var restorePassword = ""
    @Published var message: String?

    var isPasswordReady: Bool {
        password.count >= BackupService.minimumPasswordLength && password == repeated
    }

    func makeBackup(of store: CycleStore) {
        backupURL = try? BackupService.write(store.makeBackup(), password: password, today: store.today)
    }

    /// Files from other apps need permission before they can be read.
    func receive(_ result: Result<URL, Error>) {
        restorePassword = ""
        guard case let .success(url) = result else { return }
        let hasAccess = url.startAccessingSecurityScopedResource()
        pickedFile = try? Data(contentsOf: url)
        if hasAccess { url.stopAccessingSecurityScopedResource() }
    }

    func restore(into store: CycleStore) {
        do {
            let backup = try BackupService.open(pickedFile ?? Data(), password: restorePassword)
            store.restore(backup)
            message = L10n.counted("backup.restored", backup.entries.count)
        } catch {
            message = ((error as? BackupError) ?? .notABackup).message
        }
        restorePassword = ""
    }
}

struct BackupView: View {
    @EnvironmentObject private var store: CycleStore
    @StateObject var model = BackupModel()
    @State private var isPickingFile = false

    var body: some View {
        Form {
            Group {
                make
                restore
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("backup.title")
        .fileImporter(isPresented: $isPickingFile, allowedContentTypes: [.data], onCompletion: model.receive)
        .alert(
            model.message ?? "",
            isPresented: Binding(get: { model.message != nil }, set: { _ in model.message = nil })
        ) {
            Button(L10n["common.ok"]) {}
        }
    }

    private var make: some View {
        Section {
            SecureField(L10n["backup.password"], text: $model.password)
                .accessibilityIdentifier("Backup_Password")
            SecureField(L10n["backup.repeat_password"], text: $model.repeated)
                .accessibilityIdentifier("Backup_Repeat")
            Button(L10n["backup.make"]) { model.makeBackup(of: store) }
                .disabled(!model.isPasswordReady)
                .accessibilityIdentifier("Backup_Make")
            if let url = model.backupURL {
                ShareLink(item: url) {
                    Label(L10n["backup.share"], systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("Backup_Share")
            }
        } header: {
            Text(L10n["backup.make_header"])
        } footer: {
            Text(L10n.format("backup.make_help", BackupService.minimumPasswordLength))
        }
    }

    private var restore: some View {
        Section {
            Button(L10n["backup.choose_file"]) { isPickingFile = true }
                .accessibilityIdentifier("Backup_Choose")
            if model.pickedFile != nil {
                SecureField(L10n["backup.password"], text: $model.restorePassword)
                    .accessibilityIdentifier("Backup_RestorePassword")
                Button(L10n["backup.restore"]) { model.restore(into: store) }
                    .disabled(model.restorePassword.isEmpty)
                    .accessibilityIdentifier("Backup_Restore")
            }
        } header: {
            Text(L10n["backup.restore_header"])
        } footer: {
            Text(L10n["backup.restore_help"])
        }
    }
}
