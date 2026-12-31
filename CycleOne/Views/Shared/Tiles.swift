//
//  Tiles.swift
//  CycleOne
//

import SwiftUI

/// A tappable icon with a word under it. Switched on, the whole tile fills with its color.
struct IconTile: View {
    let title: String
    let icon: String
    let tint: Color
    let isOn: Bool
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            if typeSize.isAccessibilitySize {
                HStack(spacing: 14) {
                    picture.frame(width: 72)
                    word.multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
            } else {
                VStack(spacing: 6) {
                    picture
                    word
                }
            }
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .sensoryFeedback(.selection, trigger: isOn)
    }

    private var picture: some View {
        HandIcon(
            name: icon,
            size: 31,
            line: isOn ? Palette.onTint : Palette.ink,
            accent: isOn ? Palette.onTint : tint
        )
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(isOn ? tint : Palette.sunken, in: .rect(cornerRadius: Radius.tile, style: .continuous))
    }

    private var word: some View {
        Text(title)
            .font(.caption.weight(isOn ? .semibold : .regular))
            .foregroundStyle(isOn ? Palette.ink : Palette.inkSoft)
            .multilineTextAlignment(.center)
            .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            .minimumScaleFactor(0.8)
    }

    enum Radius {
        static let tile: CGFloat = 16
        static let panel: CGFloat = 20
        static let button: CGFloat = 16
    }
}

private struct TileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .scaleEffect(configuration.isPressed && !reducesMotion ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(reducesMotion ? nil : .snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// Tiles for a value where at most one can be picked. Tapping the picked one clears it.
struct ChoiceTiles<Value: Identifiable & Equatable & Illustrated>: View {
    let values: [Value]
    @Binding var selection: Value?
    let title: (Value) -> String
    let identifier: (Value) -> String
    /// Puts them all in one row, which works for up to six short words.
    let isOneRow: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        TileGrid(count: isOneRow ? values.count : nil, isSingleColumn: typeSize.isAccessibilitySize) {
            ForEach(values) { value in
                IconTile(title: title(value), icon: value.icon, tint: value.tint, isOn: selection == value) {
                    selection = selection == value ? nil : value
                }
                .accessibilityIdentifier(identifier(value))
            }
        }
    }
}

/// Columns of the same width and rows as high as their highest tile. Unlike `LazyVGrid` it always holds every
/// tile, so VoiceOver can reach the ones that aren't on screen yet.
struct TileGrid: Layout {
    var minimumWidth: CGFloat = 70
    /// A fixed number of columns, as long as the text isn't enlarged.
    var count: Int?
    var spacing: CGFloat = 10
    var lineSpacing: CGFloat = 14
    var isSingleColumn = false

    func columns(for width: CGFloat) -> Int {
        if isSingleColumn { return 1 }
        return count ?? max(Int((width + spacing) / (minimumWidth + spacing)), 1)
    }

    func columnWidth(for width: CGFloat) -> CGFloat {
        let columns = CGFloat(columns(for: width))
        return max((width - spacing * (columns - 1)) / columns, 0)
    }

    func rowHeights(_ heights: [CGFloat], columns: Int) -> [CGFloat] {
        stride(from: 0, to: heights.count, by: columns).map { start in
            heights[start ..< min(start + columns, heights.count)].max() ?? 0
        }
    }

    /// Row heights by width. SwiftUI asks for them several times on the way to one picture, and measuring text
    /// is the slow part. It starts over whenever a tile changes.
    func makeCache(subviews: Subviews) -> [CGFloat: [CGFloat]] {
        [:]
    }

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout [CGFloat: [CGFloat]]
    ) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 0)).width
        let rows = heights(of: subviews, width: width, known: &cache)
        return CGSize(width: width, height: rows.reduce(0, +) + lineSpacing * CGFloat(max(rows.count - 1, 0)))
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout [CGFloat: [CGFloat]]
    ) {
        let columns = columns(for: bounds.width)
        let side = columnWidth(for: bounds.width)
        var top = bounds.minY
        for (row, height) in heights(of: subviews, width: bounds.width, known: &cache).enumerated() {
            for column in 0 ..< min(columns, subviews.count - row * columns) {
                subviews[row * columns + column].place(
                    at: CGPoint(x: bounds.minX + CGFloat(column) * (side + spacing), y: top),
                    proposal: ProposedViewSize(width: side, height: height)
                )
            }
            top += height + lineSpacing
        }
    }

    private func heights(
        of subviews: Subviews,
        width: CGFloat,
        known: inout [CGFloat: [CGFloat]]
    ) -> [CGFloat] {
        if let rows = known[width] { return rows }
        let side = columnWidth(for: width)
        let rows = rowHeights(
            subviews.map { $0.sizeThatFits(ProposedViewSize(width: side, height: nil)).height },
            columns: columns(for: width)
        )
        known[width] = rows
        return rows
    }
}

/// A small icon with a word, for something that was logged. It only shows, it can't be pressed.
struct LoggedPill: View {
    let icon: String
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            HandIcon(name: icon, size: 20, accent: tint)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 9)
        .padding(.trailing, 12)
        .padding(.vertical, 6)
        .background(Palette.sunken, in: .rect(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// The colored square at the start of a row in a list.
struct RowIcon: View {
    let name: String
    let tint: Color

    var body: some View {
        HandIcon(name: name, size: 22, accent: tint)
            .padding(5)
            .background(Palette.sunken, in: .rect(cornerRadius: 9, style: .continuous))
    }
}

/// Icon and title of a row, for lists and forms.
struct RowLabel: View {
    let title: String
    let icon: String
    let tint: Color
    var value: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the largest text sizes the value goes under the name, or both break in the middle of words.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        HStack(spacing: 12) {
            RowIcon(name: icon, tint: tint)
            layout {
                Text(title)
                    .foregroundStyle(Palette.ink)
                if let value {
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                    Text(value)
                        .foregroundStyle(Palette.inkSoft)
                        .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                }
            }
        }
    }
}
