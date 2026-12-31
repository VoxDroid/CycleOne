//
//  ImportView.swift
//  CycleOne
//

import Combine
import SwiftUI
import UniformTypeIdentifiers

/// What someone is in the middle of when they bring a log over from another app.
final class ImportModel: ObservableObject {
    @Published private(set) var log: ImportedLog?
    @Published private(set) var isReading: Bool
    @Published private(set) var message: String?
    @Published private(set) var isDone = false

    init(isReading: Bool = false) {
        self.isReading = isReading
        #if DEBUG
            Task { if let file = UITestSetup.fileToImport() { await receive(.success(file)) } }
        #endif
    }

    func start(_ result: Result<URL, Error>) {
        Task { await receive(result) }
    }

    func receive(_ result: Result<URL, Error>) async {
        guard case let .success(url) = result else { return }
        (log, message, isDone) = (nil, nil, false)
        isReading = true
        // Files from other apps need permission before they can be read.
        let hasAccess = url.startAccessingSecurityScopedResource()
        do {
            log = try await ImportService.read(url)
        } catch {
            message = ((error as? ImportError) ?? .unknownFormat).message
        }
        if hasAccess { url.stopAccessingSecurityScopedResource() }
        isReading = false
    }

    func add(to store: CycleStore) {
        guard let log else { return }
        if store.add(log) {
            message = L10n.counted("import.done", log.entries.count)
            isDone = true
            self.log = nil
        } else {
            store.dropTrouble()
            message = L10n["common.save_failed"]
        }
    }
}

struct ImportView: View {
    @EnvironmentObject private var store: CycleStore
    @StateObject private var model: ImportModel
    @State private var isPickingFile = false

    init(model: ImportModel = ImportModel()) {
        _model = StateObject(wrappedValue: model)
        _isPickingFile = State(initialValue: false)
    }

    static let steps = ["apple_health", "clue", "flo", "drip"]

    var body: some View {
        Form {
            Group {
                Section {
                    Button { isPickingFile = true } label: {
                        RowLabel(title: L10n["import.choose"], icon: "settings.import", tint: Palette.period)
                    }
                    .disabled(model.isReading)
                    .accessibilityIdentifier("Import_Choose")
                    if model.isReading {
                        ProgressView(L10n["import.reading"])
                    }
                    if let message = model.message {
                        Text(message)
                            .foregroundStyle(Palette.ink)
                            .accessibilityIdentifier("Import_Message")
                    }
                } footer: {
                    FooterText(L10n["import.help"])
                }
                if let log = model.log {
                    preview(of: log)
                }
                Section {
                    ForEach(Self.steps, id: \.self) { source in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L10n["import.source.\(source)"])
                                .fontWeight(.semibold)
                                .foregroundStyle(Palette.ink)
                            Text(L10n["import.steps.\(source)"])
                                .font(.subheadline)
                                .foregroundStyle(Palette.inkSoft)
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    HeaderText(L10n["import.how"])
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("import.title")
        .onChange(of: model.message) { _, message in
            if let message { AccessibilityNotification.Announcement(message).post() }
        }
        .fileImporter(isPresented: $isPickingFile, allowedContentTypes: [.data], onCompletion: model.start)
    }

    /// Nothing is saved until the person has seen this.
    private func preview(of log: ImportedLog) -> some View {
        Section {
            ValueRow(L10n["import.from"], value: log.source.title)
            ValueRow(L10n["import.days"], value: "\(log.entries.count)")
            ValueRow(L10n["import.period"], value: Self.span(of: log))
            if !log.skipped.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n["import.skipped"])
                        .foregroundStyle(Palette.ink)
                    Text(Self.skipped(in: log))
                        .font(.footnote)
                        .foregroundStyle(Palette.inkSoft)
                }
            }
            Button(L10n["import.add"]) { model.add(to: store) }
                .fontWeight(.semibold)
                .accessibilityIdentifier("Import_Add")
        } header: {
            HeaderText(L10n["import.preview"])
        } footer: {
            FooterText(L10n["import.keeps_yours"])
        }
    }

    static func span(of log: ImportedLog) -> String {
        log.days.map { L10n.format("common.range", $0.lowerBound.mediumText, $0.upperBound.mediumText) } ?? ""
    }

    static func skipped(in log: ImportedLog) -> String {
        log.skipped.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(12)
            .map { "\($0.key) (\($0.value))" }.joined(separator: ", ")
    }
}
