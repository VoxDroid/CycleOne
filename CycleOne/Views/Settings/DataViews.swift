//
//  DataViews.swift
//  CycleOne
//

import Combine
import SwiftUI
import UniformTypeIdentifiers

struct ExportView: View {
    @EnvironmentObject private var store: CycleStore
    @State private var sharesFertility = false

    var body: some View {
        Form {
            Group {
                Section {
                    ShareFileButton(title: L10n["export.csv"], icon: "settings.export", id: "Export_CSV") {
                        try Self.csvFile(for: store)
                    }
                } footer: {
                    FooterText(L10n["export.csv_help"])
                }
                if store.forecast.next != nil {
                    Section {
                        if store.showsFertility {
                            Toggle(L10n["export.include_fertile"], isOn: $sharesFertility)
                                .accessibilityIdentifier("Export_Fertile")
                        }
                        ShareFileButton(title: L10n["export.calendar"], icon: "tab.calendar", id: "Export_Calendar") {
                            try Self.calendarFile(for: store, includesFertility: sharesFertility)
                        }
                        .id(sharesFertility)
                    } footer: {
                        FooterText(L10n["export.calendar_help"])
                    }
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("export.title")
    }

    static func csvFile(for store: CycleStore) throws -> URL {
        try TemporaryFiles.write(
            Data(ExportService.csv(from: store).utf8),
            name: "CycleOne \(store.today.isoString).csv"
        )
    }

    static func calendarFile(for store: CycleStore, includesFertility: Bool) throws -> URL {
        let text = ExportService.calendar(from: store, includesFertility: includesFertility)
        return try TemporaryFiles.write(Data(text.utf8), name: "CycleOne.ics")
    }
}

/// What someone is in the middle of on the backup page.
final class BackupModel: ObservableObject {
    enum Mismatch {
        case tooShort
        case different
    }

    @Published var password = ""
    @Published var repeated = ""
    @Published var restorePassword = ""
    @Published var shared: SharedFile?
    @Published var message: String?
    @Published private(set) var pickedFile: Data?
    @Published private(set) var pickedName = ""
    @Published private(set) var isWorking = false
    /// An opened backup that waits for a yes.
    @Published private(set) var opened: Backup?

    /// Why the button is still off, once there's something to say about it.
    var mismatch: Mismatch? {
        if password.isEmpty { return nil }
        if password.count < BackupService.minimumPasswordLength { return .tooShort }
        return repeated.isEmpty || repeated == password ? nil : .different
    }

    var isPasswordReady: Bool {
        password.count >= BackupService.minimumPasswordLength && password == repeated
    }

    func makeBackup(of store: CycleStore) async {
        isWorking = true
        do {
            let url = try await BackupService.write(store.makeBackup(), password: password, today: store.today)
            shared = SharedFile(urls: [url])
            store.settings.lastBackup = store.today
            (password, repeated) = ("", "")
        } catch {
            message = L10n["common.save_failed"]
        }
        isWorking = false
    }

    /// Files from other apps need permission before they can be read.
    func receive(_ result: Result<URL, Error>) {
        restorePassword = ""
        opened = nil
        guard case let .success(url) = result else { return }
        let hasAccess = url.startAccessingSecurityScopedResource()
        pickedFile = try? Data(contentsOf: url)
        pickedName = url.lastPathComponent
        if hasAccess { url.stopAccessingSecurityScopedResource() }
    }

    /// Opens the file and shows what's in it. Nothing changes until the person agrees.
    func open(for store: CycleStore) async {
        isWorking = true
        do {
            opened = try await BackupService.open(pickedFile ?? Data(), password: restorePassword)
        } catch {
            message = ((error as? BackupError) ?? .notABackup).message
        }
        restorePassword = ""
        isWorking = false
    }

    func restore(into store: CycleStore, keepsMine: Bool) {
        guard let backup = opened else { return }
        if store.restore(backup, keepsMine: keepsMine) {
            message = L10n.counted("backup.restored", backup.entries.count)
            (opened, pickedFile) = (nil, nil)
        } else {
            store.dropTrouble()
            message = L10n["common.save_failed"]
        }
    }

    static func summary(of backup: Backup, in store: CycleStore) -> String {
        let different = store.differingDays(in: backup)
        return L10n.paragraph([
            L10n.counted("backup.contains", backup.entries.count),
            different == 0 ? "" : L10n.counted("backup.differs", different),
        ].filter { !$0.isEmpty })
    }
}

struct BackupView: View {
    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var model: BackupModel
    @State private var isPickingFile = false

    init(model: BackupModel = BackupModel()) {
        _model = StateObject(wrappedValue: model)
        _isPickingFile = State(initialValue: false)
    }

    var body: some View {
        Form {
            Group {
                make
                restore
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("backup.title")
        .disabled(model.isWorking)
        .overlay { if model.isWorking { ProgressView().controlSize(.large) } }
        .fileImporter(isPresented: $isPickingFile, allowedContentTypes: [.data], onCompletion: model.receive)
        .sheet(item: $model.shared, onDismiss: { TemporaryFiles.clear() }, content: { ShareSheet(items: $0.urls) })
        .alert(
            model.message ?? "",
            isPresented: Binding(get: { model.message != nil }, set: { _ in model.message = nil })
        ) {
            Button(L10n["common.ok"]) {}
        }
    }

    private var make: some View {
        Section {
            LabeledContent(
                L10n["backup.last"],
                value: settings.lastBackup?.mediumText ?? L10n["backup.never"]
            )
            .accessibilityIdentifier("Backup_Last")
            SecureField(L10n["backup.password"], text: $model.password)
                .textContentType(.newPassword)
                .accessibilityIdentifier("Backup_Password")
            SecureField(L10n["backup.repeat_password"], text: $model.repeated)
                .textContentType(.newPassword)
                .accessibilityIdentifier("Backup_Repeat")
            if let mismatch = model.mismatch {
                Text(mismatch == .different
                    ? L10n["backup.mismatch"]
                    : L10n.format("backup.too_short", BackupService.minimumPasswordLength))
                    .font(.footnote)
                    .foregroundStyle(Palette.danger)
                    .accessibilityIdentifier("Backup_Mismatch")
            }
            Button { Task { await model.makeBackup(of: store) } } label: {
                RowLabel(title: L10n["backup.make"], icon: "settings.backup", tint: Palette.period)
            }
            .disabled(!model.isPasswordReady)
            .opacity(model.isPasswordReady ? 1 : 0.5)
            .accessibilityIdentifier("Backup_Make")
            Toggle(L10n["backup.remind"], isOn: Binding(
                get: { settings.reminders.backup },
                set: { isOn in
                    settings.reminders.backup = isOn
                    if isOn { Task { _ = await store.requestNotificationPermission() } }
                }
            ))
            .accessibilityIdentifier("Backup_Remind")
        } header: {
            HeaderText(L10n["backup.make_header"])
        } footer: {
            FooterText(L10n["backup.make_help"])
        }
    }

    private var restore: some View {
        Section {
            Button { isPickingFile = true } label: {
                RowLabel(title: L10n["backup.choose_file"], icon: "settings.import", tint: Palette.period)
            }
            .accessibilityIdentifier("Backup_Choose")
            if let backup = model.opened {
                Text(BackupModel.summary(of: backup, in: store))
                    .foregroundStyle(Palette.ink)
                    .accessibilityIdentifier("Backup_Summary")
                Button(L10n["backup.restore"]) { model.restore(into: store, keepsMine: false) }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("Backup_Restore")
                if store.differingDays(in: backup) > 0 {
                    Button(L10n["backup.restore_missing"]) { model.restore(into: store, keepsMine: true) }
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("Backup_RestoreMissing")
                }
            } else if model.pickedFile != nil {
                Text(model.pickedName)
                    .foregroundStyle(Palette.inkSoft)
                SecureField(L10n["backup.password"], text: $model.restorePassword)
                    .accessibilityIdentifier("Backup_RestorePassword")
                Button(L10n["backup.open"]) { Task { await model.open(for: store) } }
                    .disabled(model.restorePassword.isEmpty)
                    .accessibilityIdentifier("Backup_Open")
            }
        } header: {
            HeaderText(L10n["backup.restore_header"])
        } footer: {
            FooterText(L10n["backup.restore_help"])
        }
    }
}

/// Databases that couldn't be opened after an update. They stay until the owner has saved or removed them.
struct KeptDatabasesView: View {
    @State private var folders: [URL]
    @State private var shared: SharedFile?

    init(folders: [URL] = PersistenceController.keptFolders()) {
        _folders = State(initialValue: folders)
        _shared = State(initialValue: nil)
    }

    var body: some View {
        Form {
            Group {
                ForEach(folders, id: \.self) { folder in
                    Section {
                        Button { shared = SharedFile(urls: PersistenceController.files(in: folder)) } label: {
                            RowLabel(title: L10n["recovery.share"], icon: "settings.export", tint: Palette.period)
                        }
                        .accessibilityIdentifier("Kept_Share")
                        Button(L10n["common.delete"], role: .destructive) { remove(folder) }
                            .foregroundStyle(Palette.danger)
                            .accessibilityIdentifier("Kept_Delete")
                    } footer: {
                        FooterText(L10n["recovery.kept_help"])
                    }
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("recovery.kept")
        .sheet(item: $shared) { ShareSheet(items: $0.urls) }
    }

    private func remove(_ folder: URL) {
        PersistenceController.removeKept([folder])
        folders.removeAll { $0 == folder }
    }
}
