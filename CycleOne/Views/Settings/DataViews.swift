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

    init() {
        #if DEBUG
            Task { if let file = await UITestSetup.fileToRestore() { receive(.success(file)) } }
        #endif
    }

    /// Why the button is still off, once there's something to say about it.
    var mismatch: Mismatch? {
        if password.isEmpty { return nil }
        if password.count < BackupService.minimumPasswordLength { return .tooShort }
        return repeated.isEmpty || repeated == password ? nil : .different
    }

    var isPasswordReady: Bool {
        password.count >= BackupService.minimumPasswordLength && password == repeated
    }

    /// A file that nobody saved is no backup, so the date moves only once it has gone somewhere.
    func finish(isSaved: Bool, in store: CycleStore) {
        if isSaved { store.settings.lastBackup = store.today }
    }

    func makeBackup(of store: CycleStore) async {
        guard store.hasLoaded else {
            message = L10n["common.load_failed"]
            return
        }
        isWorking = true
        do {
            let url = try await BackupService.write(store.makeBackup(), password: password, today: store.today)
            shared = SharedFile(urls: [url])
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
        // Looked at before reading, because someone's holiday video would fill the memory.
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let isPlausible = size > 0 && size <= BackupService.largestFile
        pickedFile = isPlausible ? try? Data(contentsOf: url) : nil
        pickedName = url.lastPathComponent
        if pickedFile == nil { message = BackupError.notABackup.message }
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
            // On a new phone nobody has been asked yet, and the reminders that came along would stay silent.
            if store.hasReminders { Task { _ = await store.requestNotificationPermission() } }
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
            store.replacesSituation(with: backup) ? L10n["backup.other_situation"] : "",
        ].filter { !$0.isEmpty })
    }
}

struct BackupView: View {
    @EnvironmentObject private var store: CycleStore
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var model: BackupModel
    @State private var isPickingFile: Bool
    @State private var isDenied: Bool

    init(model: BackupModel = BackupModel()) {
        _model = StateObject(wrappedValue: model)
        _isDenied = State(initialValue: false)
        _isPickingFile = State(initialValue: false)
    }

    var body: some View {
        Form {
            Group {
                NotificationNotice(isDenied: isDenied)
                make
                restore
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("backup.title")
        .watchesNotifications($isDenied)
        // The reason the button stays off shows up while someone types, where VoiceOver isn't looking.
        .onChange(of: model.mismatch) { _, mismatch in
            if let mismatch { AccessibilityNotification.Announcement(Self.text(for: mismatch)).post() }
        }
        .disabled(model.isWorking)
        .overlay { if model.isWorking { ProgressView().controlSize(.large) } }
        .fileImporter(isPresented: $isPickingFile, allowedContentTypes: [.data], onCompletion: model.receive)
        .sheet(item: $model.shared, onDismiss: { TemporaryFiles.clear() }, content: { file in
            ShareSheet(items: file.urls) { model.finish(isSaved: $0, in: store) }
        })
        .alert(
            model.message ?? "",
            isPresented: Binding(get: { model.message != nil }, set: { _ in model.message = nil })
        ) {
            Button(L10n["common.ok"]) {}
        }
    }

    private static func text(for mismatch: BackupModel.Mismatch) -> String {
        switch mismatch {
        case .different: L10n["backup.mismatch"]
        case .tooShort: L10n.format("backup.too_short", BackupService.minimumPasswordLength)
        }
    }

    private var make: some View {
        Section {
            ValueRow(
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
                Text(Self.text(for: mismatch))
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
                    settings.remindToBackUp(isOn, from: store.today)
                    if isOn { Task { _ = await store.requestNotificationPermission() } }
                }
            ))
            .accessibilityIdentifier("Backup_Remind")
        } header: {
            HeaderText(L10n["backup.make_header"])
        } footer: {
            FooterText(L10n.format("backup.make_help", BackupService.minimumPasswordLength))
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
                if store.differingDays(in: backup) > 0 || store.replacesSituation(with: backup) {
                    Button(L10n["backup.restore_missing"]) { model.restore(into: store, keepsMine: true) }
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("Backup_RestoreMissing")
                }
            } else if model.pickedFile != nil {
                Text(model.pickedName)
                    .foregroundStyle(Palette.inkSoft)
                SecureField(L10n["backup.password"], text: $model.restorePassword)
                    // The keyboard covers the button, so its own key does the same.
                    .submitLabel(.go)
                    .onSubmit(openPicked)
                    .accessibilityIdentifier("Backup_RestorePassword")
                Button(L10n["backup.open"], action: openPicked)
                    .disabled(model.restorePassword.isEmpty)
                    .accessibilityIdentifier("Backup_Open")
            }
        } header: {
            HeaderText(L10n["backup.restore_header"])
        } footer: {
            FooterText(L10n["backup.restore_help"])
        }
    }

    private func openPicked() {
        Task { await model.open(for: store) }
    }
}

/// Databases that couldn't be opened after an update. They stay until the owner has saved or removed them.
struct KeptDatabasesView: View {
    @State private var folders: [URL]
    @State private var shared: SharedFile?
    @State private var doomed: URL?
    @State private var isConfirming: Bool

    init(folders: [URL] = PersistenceController.keptFolders()) {
        _folders = State(initialValue: folders)
        _shared = State(initialValue: nil)
        _doomed = State(initialValue: nil)
        _isConfirming = State(initialValue: false)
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
                        Button(L10n["common.delete"], role: .destructive) {
                            doomed = folder
                            isConfirming = true
                        }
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
        .sheet(item: $shared) { ShareSheet(items: $0.urls) { _ in } }
        .alert(L10n["recovery.delete_title"], isPresented: $isConfirming) {
            Button(L10n["common.delete"], role: .destructive, action: removeDoomed)
            Button(L10n["common.cancel"], role: .cancel) {}
        } message: {
            Text(L10n["recovery.delete_message"])
        }
    }

    private func removeDoomed() {
        PersistenceController.removeKept([doomed].compactMap { $0 })
        folders.removeAll { $0 == doomed }
    }
}
