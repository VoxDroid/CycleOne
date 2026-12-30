//
//  DataViews.swift
//  CycleOne
//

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

struct BackupView: View {
    @EnvironmentObject private var store: CycleStore
    @State private var password = ""
    @State private var repeated = ""
    @State private var backupURL: URL?
    @State private var isPickingFile = false
    @State private var pickedFile: Data?
    @State private var restorePassword = ""
    @State private var message: String?

    private var isPasswordReady: Bool {
        password.count >= BackupService.minimumPasswordLength && password == repeated
    }

    var body: some View {
        Form {
            Group {
                Section {
                    SecureField(L10n["backup.password"], text: $password)
                        .accessibilityIdentifier("Backup_Password")
                    SecureField(L10n["backup.repeat_password"], text: $repeated)
                        .accessibilityIdentifier("Backup_Repeat")
                    Button(L10n["backup.make"], action: makeBackup)
                        .disabled(!isPasswordReady)
                        .accessibilityIdentifier("Backup_Make")
                    if let backupURL {
                        ShareLink(item: backupURL) {
                            Label(L10n["backup.share"], systemImage: "square.and.arrow.up")
                        }
                        .accessibilityIdentifier("Backup_Share")
                    }
                } header: {
                    Text(L10n["backup.make_header"])
                } footer: {
                    Text(L10n.format("backup.make_help", BackupService.minimumPasswordLength))
                }
                Section {
                    Button(L10n["backup.choose_file"]) { isPickingFile = true }
                        .accessibilityIdentifier("Backup_Choose")
                    if pickedFile != nil {
                        SecureField(L10n["backup.password"], text: $restorePassword)
                            .accessibilityIdentifier("Backup_RestorePassword")
                        Button(L10n["backup.restore"], action: restore)
                            .disabled(restorePassword.isEmpty)
                            .accessibilityIdentifier("Backup_Restore")
                    }
                } header: {
                    Text(L10n["backup.restore_header"])
                } footer: {
                    Text(L10n["backup.restore_help"])
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("backup.title")
        .onChange(of: password) { backupURL = nil }
        .fileImporter(isPresented: $isPickingFile, allowedContentTypes: [.data], onCompletion: receive)
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { _ in message = nil })) {
            Button(L10n["common.ok"]) {}
        }
    }

    private func makeBackup() {
        backupURL = try? BackupService.write(store.makeBackup(), password: password, today: store.today)
    }

    private func receive(_ result: Result<URL, Error>) {
        pickedFile = Self.contents(of: result)
        restorePassword = ""
    }

    private func restore() {
        message = Self.restore(pickedFile ?? Data(), password: restorePassword, into: store)
        restorePassword = ""
    }

    /// Files from other apps need permission before they can be read.
    static func contents(of result: Result<URL, Error>) -> Data? {
        guard case let .success(url) = result else { return nil }
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer {
            if hasAccess { url.stopAccessingSecurityScopedResource() }
        }
        return try? Data(contentsOf: url)
    }

    static func restore(_ data: Data, password: String, into store: CycleStore) -> String {
        do {
            let backup = try BackupService.open(data, password: password)
            store.restore(backup)
            return L10n.counted("backup.restored", backup.entries.count)
        } catch {
            return ((error as? BackupError) ?? .notABackup).message
        }
    }
}
