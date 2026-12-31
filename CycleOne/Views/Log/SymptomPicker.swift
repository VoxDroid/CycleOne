//
//  SymptomPicker.swift
//  CycleOne
//

import SwiftUI

struct SymptomPicker: View {
    @EnvironmentObject private var store: CycleStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var selection: Set<String>
    @State private var isAdding: Bool
    @State private var newName: String

    init(selection: Binding<Set<String>>) {
        _selection = selection
        _isAdding = State(initialValue: false)
        _newName = State(initialValue: "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(SymptomCategory.allCases) { category in
                let symptoms = Self.symptoms(in: category, from: store, selection: selection)
                VStack(alignment: .leading, spacing: 10) {
                    Text(category.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.inkSoft)
                        .accessibilityAddTraits(.isHeader)
                    TileGrid(isSingleColumn: typeSize.isAccessibilitySize) {
                        ForEach(symptoms) { symptom in
                            IconTile(
                                title: symptom.title,
                                icon: symptom.icon,
                                tint: symptom.tint,
                                isOn: selection.contains(symptom.id)
                            ) {
                                selection.formSymmetricDifference([symptom.id])
                            }
                            .accessibilityIdentifier("Symptom_\(symptom.id)")
                        }
                    }
                }
            }
            Button {
                isAdding = true
            } label: {
                Label(L10n["log.add_symptom"], systemImage: "plus")
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("Log_AddSymptom")
        }
        .alert(L10n["log.add_symptom"], isPresented: $isAdding) {
            TextField(L10n["log.symptom_name"], text: $newName)
                .accessibilityIdentifier("Log_SymptomName")
            Button(L10n["common.add"], action: add)
            Button(L10n["common.cancel"], role: .cancel) { newName = "" }
        }
    }

    private func add() {
        if let symptom = store.addSymptom(named: newName, category: .other) {
            selection.insert(symptom.id)
        }
        newName = ""
    }

    /// The current symptoms, plus removed ones that this day still has.
    static func symptoms(
        in category: SymptomCategory,
        from store: CycleStore,
        selection: Set<String>
    ) -> [SymptomType] {
        let current = store.symptomTypes
        let removed = selection.subtracting(current.map(\.id)).sorted().map(store.symptom)
        return (current + removed).filter { $0.category == category }
    }
}
