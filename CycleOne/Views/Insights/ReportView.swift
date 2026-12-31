//
//  ReportView.swift
//  CycleOne
//

import SwiftUI

struct ReportView: View {
    @EnvironmentObject private var store: CycleStore
    @State private var cycleCount = 6
    @State private var includesNotes = false

    static let choices = [3, 6, 12]

    var body: some View {
        Form {
            Group {
                Section {
                    Picker(L10n["report.how_many"], selection: $cycleCount) {
                        ForEach(Self.choices, id: \.self) { count in
                            Text(L10n.format("report.last_cycles", count)).tag(count)
                        }
                    }
                    .accessibilityIdentifier("Report_Count")
                    Toggle(L10n["report.include_notes"], isOn: $includesNotes)
                        .accessibilityIdentifier("Report_Notes")
                } footer: {
                    FooterText(L10n["report.help"])
                }
                Section {
                    // Made anew for every choice, and only once somebody asks for it.
                    ShareFileButton(title: L10n["report.share"], icon: "action.report", id: "Report_Share") {
                        try Self.file(for: store, cycleCount: cycleCount, includesNotes: includesNotes)
                    }
                    .id("\(cycleCount) \(includesNotes)")
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("report.title")
        .accessibilityIdentifier("ReportViewRoot")
    }

    static func file(for store: CycleStore, cycleCount: Int, includesNotes: Bool) throws -> URL {
        let content = ReportContent(store: store, cycleCount: cycleCount, includesNotes: includesNotes)
        return try TemporaryFiles.write(
            ReportRenderer().render(content),
            name: "CycleOne \(store.today.isoString).pdf"
        )
    }
}
