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
        let usual = Self.usual(in: store)
        VStack(alignment: .leading, spacing: 20) {
            if !usual.isEmpty {
                group(L10n["log.usual_symptoms"], usual, id: "Usual")
            }
            ForEach(SymptomCategory.allCases) { category in
                group(
                    category.title,
                    Self.symptoms(in: category, from: store, selection: selection),
                    id: "Symptom"
                )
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

    private func group(_ title: String, _ symptoms: [SymptomType], id: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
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
                    .accessibilityIdentifier("\(id)_\(symptom.id)")
                }
            }
        }
    }

    private func add() {
        if let symptom = store.addSymptom(named: newName, category: .other) {
            selection.insert(symptom.id)
            newName = ""
        }
    }

    /// The ones logged most often lately, for one press instead of a search. None until there's a habit.
    static func usual(in store: CycleStore) -> [SymptomType] {
        let recent = store.entries.values.filter { store.today - $0.day <= 180 }.flatMap(\.symptoms)
        let counts = Dictionary(recent.map { ($0, 1) }, uniquingKeysWith: +).filter { $0.value >= 3 }
        let symptoms = counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map { store.symptom(id: $0.key) }
        return Array(symptoms.filter { !$0.isArchived }.prefix(4))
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
