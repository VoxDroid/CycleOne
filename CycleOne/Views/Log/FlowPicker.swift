//
//  FlowPicker.swift
//  CycleOne
//

import SwiftUI

/// The five flow levels in one row. "None" is an answer of its own, and tapping a level again takes it back.
struct FlowPicker: View {
    @Binding var selection: FlowLevel?

    var body: some View {
        ChoiceTiles(
            values: FlowLevel.allCases,
            selection: $selection,
            title: \.title,
            identifier: { "Flow_\($0.key)" },
            isOneRow: true
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(LogSection.flow.title)
    }
}
