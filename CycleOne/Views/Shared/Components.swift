//
//  Components.swift
//  CycleOne
//

import SwiftUI

/// A titled block of content on the paper background.
struct Panel<Content: View>: View {
    let title: String?
    let detail: String?
    let content: Content

    /// - Parameter detail: A few words at the end of the title line, such as the value that was picked.
    init(_ title: String? = nil, detail: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.detail = detail
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    if let detail {
                        Spacer(minLength: 12)
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkSoft)
                            .multilineTextAlignment(.trailing)
                    }
                }
                .padding(.horizontal, 4)
            }
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: .rect(cornerRadius: IconTile.Radius.panel, style: .continuous))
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
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(isEnabled ? Palette.onTint : Palette.inkSoft)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 50)
            // Switched off it's only an outline, because faded words on a faded color can't be read.
            .background(
                isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear),
                in: .rect(cornerRadius: IconTile.Radius.button, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: IconTile.Radius.button, style: .continuous)
                    .strokeBorder(isEnabled ? .clear : Palette.hairline, lineWidth: 1.5)
            }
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
            .background(Palette.sunken, in: .rect(cornerRadius: IconTile.Radius.button, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// Places views left to right and starts a new line when the next one doesn't fit.
struct WrapLayout: Layout {
    var spacing: CGFloat = 8
    var isCentered = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.init(width: proposal.width, height: nil)) }
        let size = arrange(sizes, width: proposal.width ?? .infinity).size
        return CGSize(width: isCentered ? proposal.width ?? size.width : size.width, height: size.height)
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
        var lineStart = 0

        // Moves the finished line to the middle.
        func endLine() {
            guard isCentered, width.isFinite else { return }
            let shift = max((width - (origin.x - spacing)) / 2, 0)
            for index in lineStart ..< frames.count {
                frames[index].origin.x += shift
            }
            lineStart = frames.count
        }

        for size in sizes {
            if origin.x > 0, origin.x + size.width > width {
                endLine()
                origin = CGPoint(x: 0, y: origin.y + lineHeight + spacing)
                lineHeight = 0
            }
            frames.append(CGRect(origin: origin, size: size))
            origin.x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
            widest = max(widest, origin.x - spacing)
        }
        endLine()
        return (CGSize(width: widest, height: origin.y + lineHeight), frames)
    }
}

extension View {
    /// The background every screen sits on.
    func paperBackground() -> some View {
        background(Palette.paper.ignoresSafeArea())
            // Without this, text sliding under the title makes both hard to read.
            .toolbarBackground(Palette.paper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .overlay(alignment: .bottom) { BottomFade() }
    }

    /// Keeps lines readable on an iPad.
    func readableWidth() -> some View {
        frame(maxWidth: 640).frame(maxWidth: .infinity)
    }

    /// Says that something couldn't be saved while the screen it was typed on is still there.
    func saveFailedAlert(_ isShown: Binding<Bool>, tryAgain: @escaping () -> Void) -> some View {
        alert(L10n["common.save_failed"], isPresented: isShown) {
            // The alert is still closing, and one that comes up right now would close along with it.
            Button(L10n["common.try_again"]) { DispatchQueue.main.async(execute: tryAgain) }
            Button(L10n["common.cancel"], role: .cancel) {}
        }
    }
}

/// Lets the page fade out behind the tab bar and the home indicator, so words never show through them.
private struct BottomFade: View {
    var body: some View {
        GeometryReader { proxy in
            let height = proxy.safeAreaInsets.bottom + 18
            LinearGradient(
                stops: [
                    .init(color: Palette.paper.opacity(0), location: 0),
                    .init(color: Palette.paper.opacity(0.92), location: min(26 / height, 1)),
                    .init(color: Palette.paper, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: height)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(edges: .bottom)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
