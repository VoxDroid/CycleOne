//
//  CycleDial.swift
//  CycleOne
//

import SwiftUI

/// The ring with words in the middle. Dragging along it looks at other days of the cycle.
struct CycleDial: View {
    @ObservedObject var store: CycleStore
    let cycle: CycleSpan
    let ring: RingModel
    /// Counted from 0 at the start of the cycle. `nil` shows today.
    @State var lookedAt: Int?
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 58
    @Environment(\.dynamicTypeSize) private var typeSize

    private var todayOffset: Int {
        store.today - cycle.start
    }

    private var offset: Int {
        lookedAt ?? todayOffset
    }

    private var day: CalendarDay {
        cycle.start + offset
    }

    var body: some View {
        VStack(spacing: 12) {
            GeometryReader { proxy in
                let size = min(proxy.size.width, proxy.size.height)
                ZStack {
                    CycleRing(model: ring, markedOffset: offset)
                        .contentShape(RibbonShape(from: 0, to: 1, outerRadius: 56, halfWidth: { _ in 11 }))
                        .highPriorityGesture(
                            DragGesture(minimumDistance: 3).onChanged { look(at: $0.location, size: size) }
                        )
                    VStack(spacing: 2) {
                        number
                        if !typeSize.isAccessibilitySize { sentences }
                    }
                    .frame(width: size * 0.7)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .aspectRatio(1, contentMode: .fit)
            // The largest text sizes don't fit inside the ring.
            if typeSize.isAccessibilitySize { sentences }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spokenText(for: day, in: store, cycle: cycle))
        .accessibilityHint(L10n["today.dial_hint"])
        .accessibilityIdentifier("CycleDial")
        .accessibilityAdjustableAction(step)
    }

    @ViewBuilder
    private var number: some View {
        Text(L10n["today.day"])
            .font(.subheadline)
            .foregroundStyle(Palette.inkSoft)
        Text("\(offset + 1)")
            .font(.system(size: min(numberSize, 90), weight: .bold))
            .monospacedDigit()
            .foregroundStyle(Palette.ink)
            .contentTransition(.numericText())
    }

    private var sentences: some View {
        VStack(spacing: 2) {
            if let phase = store.phase(on: day), store.settings.showsFertility || phase == .period {
                Text(phase.title)
                    .font(.headline)
                    .foregroundStyle(phase.color)
            }
            Text(lookedAt == nil ? CycleSummary.countdown(on: store.today, in: store) : day.longText)
                .font(.subheadline)
                .foregroundStyle(Palette.inkSoft)
            if lookedAt != nil {
                Button(L10n["today.back_to_today"]) {
                    withAnimation(.snappy) { lookedAt = nil }
                }
                .font(.subheadline.weight(.semibold))
                .padding(.top, 6)
                .accessibilityIdentifier("Dial_BackToToday")
            }
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.6)
    }

    private func look(at point: CGPoint, size: CGFloat) {
        let found = ring.offset(atFraction: Self.fraction(of: point, size: size))
        withAnimation(.snappy(duration: 0.15)) {
            lookedAt = found == todayOffset ? nil : found
        }
    }

    private func step(_ direction: AccessibilityAdjustmentDirection) {
        lookedAt = Self.stepped(from: offset, direction: direction, length: ring.length, today: todayOffset)
    }

    /// How far round the ring a point is, starting at the top and going clockwise.
    static func fraction(of point: CGPoint, size: CGFloat) -> Double {
        let angle = atan2(point.x - size / 2, size / 2 - point.y)
        return (angle < 0 ? angle + 2 * .pi : angle) / (2 * .pi)
    }

    static func stepped(
        from offset: Int,
        direction: AccessibilityAdjustmentDirection,
        length: Int,
        today: Int
    ) -> Int? {
        let next = direction == .increment ? offset + 1 : offset - 1
        let kept = min(max(next, 0), max(length - 1, today))
        return kept == today ? nil : kept
    }

    static func spokenText(for day: CalendarDay, in store: CycleStore, cycle: CycleSpan) -> String {
        var parts = [day.longText, L10n.format("today.cycle_day", cycle.cycleDay(of: day))]
        if let phase = store.phase(on: day), store.settings.showsFertility || phase == .period {
            parts.append(phase.title)
        }
        parts.append(CycleSummary.countdown(on: day, in: store))
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
