//
//  FlowPicker.swift
//  CycleOne
//

import SwiftUI

struct FlowPicker: View {
    @Binding var selection: FlowLevel
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 4) {
                ForEach(FlowLevel.allCases) { level in
                    option(level) {
                        HStack(spacing: 14) {
                            FlowDrop(flow: level, size: 30)
                            Text(level.title)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                    }
                }
            }
        } else {
            HStack(alignment: .top, spacing: 2) {
                ForEach(FlowLevel.allCases) { level in
                    option(level) {
                        VStack(spacing: 6) {
                            FlowDrop(flow: level)
                            Text(level.title)
                                .font(.caption)
                                .lineLimit(2)
                                .minimumScaleFactor(0.8)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private func option(_ level: FlowLevel, @ViewBuilder label: () -> some View) -> some View {
        let isOn = selection == level
        return Button {
            selection = level
        } label: {
            label()
                .fontWeight(isOn ? .semibold : .regular)
                .foregroundStyle(isOn ? Palette.ink : Palette.inkSoft)
                .padding(.vertical, 10)
                .background(isOn ? Palette.sunken : .clear, in: .rect(cornerRadius: 12, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(level.title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("Flow_\(level.key)")
    }
}
