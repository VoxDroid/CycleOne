//
//  CycleRing.swift
//  CycleOne
//

import SwiftUI

/// The shape of one cycle, ready to draw. Offsets count from the first day of the period, which is 0.
nonisolated struct RingModel: Codable, Equatable, Sendable {
    var length: Int
    var periodLength: Int
    /// `nil` when estimates are off or the fertile window is hidden.
    var fertileStart: Int?
    var fertileEnd: Int?
    var ovulation: Int?

    /// Where a day sits on the ring, from 0 at the top round to 1. Late days wait at the top.
    func fraction(ofOffset offset: Int) -> Double {
        min(max((Double(offset) + 0.5) / Double(length), 0), 1)
    }

    func offset(atFraction fraction: Double) -> Int {
        min(max(Int(fraction * Double(length)), 0), length - 1)
    }

    /// Half the thickness of the teal line. It swells toward ovulation the way the icon's line does.
    func trackHalfWidth(at fraction: Double) -> Double {
        guard let fertileStart, let fertileEnd, let ovulation else { return RingStyle.thin }
        let position = fraction * Double(length)
        let peak = Double(ovulation) + 0.5
        let reach = position < peak
            ? peak - Double(fertileStart) + 1
            // Longer than the window, so the line thins out gently on its way back.
            : Double(fertileEnd) + 4.5 - Double(ovulation) - 0.5
        let closeness = max(0, 1 - abs(position - peak) / reach)
        let eased = closeness * closeness * (3 - 2 * closeness)
        return RingStyle.thin + (RingStyle.swell - RingStyle.thin) * eased
    }

    /// Half the thickness of the rose line: full at the start of the period and thinner toward its end.
    func periodHalfWidth(at fraction: Double) -> Double {
        let end = periodEndFraction
        let taperStart = end * 0.1
        guard fraction > taperStart else { return RingStyle.thick }
        let progress = min((fraction - taperStart) / (end - taperStart), 1)
        let eased = progress * progress * (3 - 2 * progress)
        return RingStyle.thick + (RingStyle.thin - RingStyle.thick) * eased
    }

    /// How far from the center the marker sits, so that it stays in the middle of the line below it.
    func markerRadius(at fraction: Double) -> Double {
        let isPeriod = fraction < periodEndFraction
        return RingStyle.outerRadius - (isPeriod ? periodHalfWidth(at: fraction) : trackHalfWidth(at: fraction))
    }

    var periodEndFraction: Double {
        min(Double(periodLength) / Double(length), 1)
    }
}

/// Thickness in units of a ring with a diameter of 100.
nonisolated enum RingStyle {
    static let thin = 1.5
    static let swell = 3.6
    static let thick = 4.6
    /// Everything hangs from the same outer edge, like in the icon, so the outside stays a perfect circle.
    static let outerRadius = 46.5
}

/// A band inside a circle whose thickness changes on the way round.
nonisolated struct RibbonShape: Shape {
    var from: Double
    var to: Double
    var outerRadius = RingStyle.outerRadius
    var halfWidth: @Sendable (Double) -> Double

    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / 100
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let steps = max(Int((to - from) * 240), 2)

        func point(_ fraction: Double, _ depth: Double) -> CGPoint {
            let angle = fraction * 2 * .pi - .pi / 2
            let radius = (outerRadius - depth) * unit
            return CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
        }

        let fractions = (0 ... steps).map { from + (to - from) * Double($0) / Double(steps) }
        var path = Path()
        path.addLines(fractions.map { point($0, 0) })
        for fraction in fractions.reversed() {
            path.addLine(to: point(fraction, halfWidth(fraction) * 2))
        }
        path.closeSubpath()

        for end in [from, to] {
            let middle = point(end, halfWidth(end))
            let radius = halfWidth(end) * unit
            path.addEllipse(in: CGRect(
                x: middle.x - radius,
                y: middle.y - radius,
                width: radius * 2,
                height: radius * 2
            ))
        }
        return path
    }
}

/// The ring from the app icon, drawn from real data. The top is day 1, and the ring closes when the next
/// period is due.
struct CycleRing: View {
    let model: RingModel
    /// The day the marker sits on, counted from 0.
    let markedOffset: Int

    var body: some View {
        let marked = model.fraction(ofOffset: markedOffset)
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            ZStack {
                RibbonShape(from: 0, to: 1, halfWidth: { model.trackHalfWidth(at: $0) })
                    .fill(Palette.fertile.opacity(0.32))
                RibbonShape(from: 0, to: marked, halfWidth: { model.trackHalfWidth(at: $0) })
                    .fill(Palette.fertile)
                RibbonShape(from: 0, to: model.periodEndFraction, halfWidth: { model.periodHalfWidth(at: $0) })
                    .fill(Palette.period)
                Circle()
                    .fill(Palette.surface)
                    .overlay(Circle().strokeBorder(Palette.ink, lineWidth: size * 0.018))
                    .frame(width: size * 0.115, height: size * 0.115)
                    .offset(y: -size * model.markerRadius(at: marked) / 100)
                    .rotationEffect(.degrees(marked * 360))
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
