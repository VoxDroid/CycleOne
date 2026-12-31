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
    @Binding var lookedAt: Int?
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 58
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    /// Flying west can put today before a period that was already logged.
    private var todayOffset: Int {
        max(store.today - cycle.start, 0)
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
                        .contentShape(RibbonShape(from: 0, to: 1, halfWidth: { _ in 13 }))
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
        .sensoryFeedback(.selection, trigger: offset)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n["today.dial"])
        .accessibilityValue(Self.spokenText(for: day, in: store, cycle: cycle))
        .accessibilityHint(L10n["today.dial_hint"])
        .accessibilityIdentifier("CycleDial")
        .accessibilityAdjustableAction(step)
        .accessibilityAction(named: Text(L10n["today.back_to_today"])) { lookedAt = nil }
    }

    /// "Day" stands above the number in English and under it in Japanese, so each language has both places.
    @ViewBuilder
    private var number: some View {
        affix("today.dial_above")
        Text("\(offset + 1)")
            .font(.system(size: min(numberSize, 90), weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(Palette.ink)
            .contentTransition(reducesMotion ? .identity : .numericText())
        affix("today.dial_below")
    }

    @ViewBuilder
    private func affix(_ key: String) -> some View {
        let text = L10n[key]
        if !text.isEmpty {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Palette.inkSoft)
        }
    }

    private var sentences: some View {
        VStack(spacing: 2) {
            if let headline = CycleSummary.headline(for: day, in: store) {
                Text(headline.text)
                    .font(.headline)
                    .foregroundStyle(headline.kind.color)
            }
            Text(lookedAt == nil ? CycleSummary.words(for: store.moment(on: store.today)) : day.longText)
                .font(.subheadline)
                .foregroundStyle(Palette.inkSoft)
            if lookedAt != nil {
                Button(L10n["today.back_to_today"]) {
                    withAnimation(reducesMotion ? nil : .snappy) { lookedAt = nil }
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
                .accessibilityIdentifier("Dial_BackToToday")
            }
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.6)
    }

    private func look(at point: CGPoint, size: CGFloat) {
        let found = ring.offset(atFraction: Self.fraction(of: point, size: size))
        withAnimation(reducesMotion ? nil : .snappy(duration: 0.15)) {
            lookedAt = found == todayOffset ? nil : found
        }
    }

    func step(_ direction: AccessibilityAdjustmentDirection) {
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
        if let headline = CycleSummary.headline(for: day, in: store) {
            parts.append(headline.text)
        }
        parts.append(CycleSummary.words(for: store.moment(on: day)))
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

extension CycleSummary.Kind {
    var color: Color {
        switch self {
        case .period: Palette.period
        case .fertile: Palette.fertileText
        case .plain: Palette.ink
        }
    }
}

/// What the colors of the ring stand for.
struct RingLegend: View {
    let showsFertility: Bool

    var body: some View {
        WrapLayout(spacing: 16, isCentered: true) {
            item(L10n["phase.period"]) { Capsule().fill(Palette.period).frame(width: 18, height: 8) }
            if showsFertility {
                item(L10n["today.fertile_days"]) { Capsule().fill(Palette.fertile).frame(width: 18, height: 6) }
                item(L10n["today.ovulation"]) {
                    Circle().fill(Palette.fertile).frame(width: 12, height: 12)
                        .overlay(Circle().fill(Palette.surface).frame(width: 6, height: 6))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func item(_ title: String, @ViewBuilder swatch: () -> some View) -> some View {
        HStack(spacing: 6) {
            swatch()
            Text(title)
                .font(.caption)
                .foregroundStyle(Palette.inkSoft)
        }
    }
}
