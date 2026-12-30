//
//  Components.swift
//  CycleOne
//

import SwiftUI

/// A titled block of content on the paper background.
struct Panel<Content: View>: View {
    let title: String?
    let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 4)
            }
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: .rect(cornerRadius: 18, style: .continuous))
        }
    }
}

/// A line between rows, set in from the edge like the text.
struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(height: 1)
            .padding(.leading, 16)
    }
}

struct FilledButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.onAccent)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(.tint, in: .rect(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .multilineTextAlignment(.center)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Palette.sunken, in: .rect(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// A tappable word that can be on or off.
struct Chip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(isOn ? .semibold : .regular))
                .foregroundStyle(isOn ? AnyShapeStyle(Color.onAccent) : AnyShapeStyle(Palette.ink))
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(
                    isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(Palette.sunken),
                    in: .rect(cornerRadius: 12, style: .continuous)
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Chips for a value where at most one can be picked. Tapping the picked one clears it.
struct ChoiceChips<Value: Identifiable & Equatable>: View {
    let values: [Value]
    @Binding var selection: Value?
    let title: (Value) -> String
    let identifier: (Value) -> String

    var body: some View {
        WrapLayout(spacing: 8) {
            ForEach(values) { value in
                Chip(title: title(value), isOn: selection == value) {
                    selection = selection == value ? nil : value
                }
                .accessibilityIdentifier(identifier(value))
            }
        }
    }
}

/// Places views left to right and starts a new line when the next one doesn't fit.
struct WrapLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.init(width: proposal.width, height: nil)) }
        return arrange(sizes, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.init(width: bounds.width, height: nil)) }
        for (subview, frame) in zip(subviews, arrange(sizes, width: bounds.width).frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    func arrange(_ sizes: [CGSize], width: CGFloat) -> (size: CGSize, frames: [CGRect]) {
        var origin = CGPoint.zero
        var lineHeight: CGFloat = 0
        var widest: CGFloat = 0
        var frames: [CGRect] = []
        for size in sizes {
            if origin.x > 0, origin.x + size.width > width {
                origin = CGPoint(x: 0, y: origin.y + lineHeight + spacing)
                lineHeight = 0
            }
            frames.append(CGRect(origin: origin, size: size))
            origin.x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
            widest = max(widest, origin.x - spacing)
        }
        return (CGSize(width: widest, height: origin.y + lineHeight), frames)
    }
}

/// A drop that fills up with the flow level.
struct FlowDrop: View {
    let flow: FlowLevel
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            Image(systemName: "drop.fill")
                .foregroundStyle(Palette.period)
                .mask(alignment: .bottom) {
                    Rectangle().frame(height: size * 1.2 * CGFloat(flow.intensity) / 4)
                }
            Image(systemName: "drop")
                .foregroundStyle(flow == .none ? Palette.inkSoft : Palette.period)
        }
        .font(.system(size: size))
        .frame(width: size * 1.1, height: size * 1.2)
        .accessibilityHidden(true)
    }
}

extension CyclePhase {
    var title: String {
        L10n.string("phase.\(rawValue)")
    }

    var explanation: String {
        L10n.string("phase.\(rawValue).about")
    }

    var color: Color {
        switch self {
        case .period: Palette.period
        case .ovulation: Palette.fertileText
        case .follicular, .luteal: Palette.inkSoft
        }
    }
}

extension View {
    /// The background every screen sits on.
    func paperBackground() -> some View {
        background(Palette.paper.ignoresSafeArea())
            // Without this, text sliding under the title makes both hard to read.
            .toolbarBackground(Palette.paper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }

    /// Keeps lines readable on an iPad.
    func readableWidth() -> some View {
        frame(maxWidth: 640).frame(maxWidth: .infinity)
    }
}
