//
//  CycleRing.swift
//  CycleOneShared
//

import SwiftUI

/// The shape of one cycle, ready to draw. Offsets count from the first day of the period, which is 0.
nonisolated struct RingModel: Codable, Equatable, Sendable {
    var length: Int
    var periodLength: Int
    /// `nil` when estimates are off or the fertile days are hidden.
    var fertileStart: Int?
    var fertileEnd: Int?
    var ovulation: Int?

    /// Where the middle of a day sits on the ring, from 0 at the top round to 1. Late days wait at the top.
    func fraction(ofOffset offset: Int) -> Double {
        (Double(min(max(offset, 0), length - 1)) + 0.5) / Double(length)
    }

    func offset(atFraction fraction: Double) -> Int {
        min(max(Int(fraction * Double(length)), 0), length - 1)
    }

    var periodDays: ClosedRange<Int> {
        0 ... min(max(periodLength, 1), length) - 1
    }

    /// `nil` when the period covers it, which happens in very short cycles.
    var fertileDays: ClosedRange<Int>? {
        guard let fertileStart, let fertileEnd else { return nil }
        let first = max(fertileStart, periodDays.upperBound + 1)
        let last = min(fertileEnd, length - 1)
        return first <= last ? first ... last : nil
    }

    /// Days that are neither period nor fertile, drawn as one bead each.
    var plainDays: [Int] {
        (0 ..< length).filter { !periodDays.contains($0) && fertileDays?.contains($0) != true }
    }
}

/// Sizes in units of a ring with a diameter of 100. Everything is centered on the same circle.
nonisolated enum RingStyle {
    static let radius = 42.5
    static let bead = 1.35
    static let marker = 6.0

    /// Full at the start of a period and a little thinner toward its end, like the stroke in the icon.
    static func periodHalfWidth(_ progress: Double) -> Double {
        4.6 - 1.4 * progress * progress * (3 - 2 * progress)
    }

    /// The same at both ends, and a little fuller in the middle.
    static func fertileHalfWidth(_ progress: Double) -> Double {
        1.8 + 1.4 * pow(sin(.pi * min(max(progress, 0), 1)), 0.6)
    }
}

/// A band along a circle, with round ends and a thickness that can change on the way.
nonisolated struct RibbonShape: Shape {
    /// Fractions of the circle, from the top clockwise.
    var from: Double
    var to: Double
    var radius = RingStyle.radius
    /// Half the thickness, for a progress of 0 at the start to 1 at the end.
    var halfWidth: @Sendable (Double) -> Double

    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / 100
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let steps = max(Int((to - from) * 240), 2)

        func point(_ step: Int, _ side: Double) -> CGPoint {
            let progress = Double(step) / Double(steps)
            let angle = (from + (to - from) * progress) * 2 * .pi - .pi / 2
            let distance = (radius + side * halfWidth(progress)) * unit
            return CGPoint(x: center.x + cos(angle) * distance, y: center.y + sin(angle) * distance)
        }

        var path = Path()
        path.addLines((0 ... steps).map { point($0, 1) } + (0 ... steps).reversed().map { point($0, -1) })
        path.closeSubpath()
        for step in [0, steps] {
            let middle = point(step, 0)
            let round = halfWidth(Double(step) / Double(steps)) * unit
            path.addEllipse(in: CGRect(x: middle.x - round, y: middle.y - round, width: round * 2, height: round * 2))
        }
        return path
    }
}

/// The ring from the app icon, drawn from real data. The top is day 1, and every bead after it is a day.
struct CycleRing: View {
    let model: RingModel
    /// The day the marker sits on, counted from 0.
    let markedOffset: Int
    /// Too small for beads, as on the lock screen, so a plain line stands in for them.
    var isCompact = false

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            ZStack {
                if isCompact {
                    Circle()
                        .stroke(Palette.inkSoft.opacity(0.5), lineWidth: size * 0.03)
                        .frame(width: size * 0.85, height: size * 0.85)
                } else {
                    ForEach(model.plainDays, id: \.self) { day in
                        Circle()
                            .fill(day <= markedOffset ? Palette.ink : Palette.inkSoft.opacity(0.45))
                            .frame(width: size * 0.027, height: size * 0.027)
                            .onRing(model.fraction(ofOffset: day), size: size)
                    }
                }
                if let fertile = model.fertileDays {
                    band(fertile, RingStyle.fertileHalfWidth).fill(Palette.fertile)
                    if let ovulation = model.ovulation, fertile.contains(ovulation) {
                        Circle()
                            .fill(Palette.surface)
                            .frame(width: size * 0.038, height: size * 0.038)
                            .onRing(model.fraction(ofOffset: ovulation), size: size)
                    }
                }
                band(model.periodDays, RingStyle.periodHalfWidth).fill(Palette.period)
                Circle()
                    .fill(Palette.surface)
                    .overlay(Circle().strokeBorder(Palette.ink, lineWidth: size * (isCompact ? 0.035 : 0.02)))
                    .frame(width: size * 0.13, height: size * 0.13)
                    .onRing(model.fraction(ofOffset: markedOffset), size: size)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func band(_ days: ClosedRange<Int>, _ width: @escaping @Sendable (Double) -> Double) -> RibbonShape {
        RibbonShape(
            from: model.fraction(ofOffset: days.lowerBound),
            to: model.fraction(ofOffset: days.upperBound),
            halfWidth: width
        )
    }
}

private extension View {
    /// Moves a view from the center out to its place on the ring.
    func onRing(_ fraction: Double, size: CGFloat) -> some View {
        offset(y: -size * RingStyle.radius / 100).rotationEffect(.degrees(fraction * 360))
    }
}
