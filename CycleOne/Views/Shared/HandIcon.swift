//
//  HandIcon.swift
//  CycleOne
//

import SwiftUI

/// One of the app's own icons. Each is drawn in two layers, a line and an accent, that can take different colors.
struct HandIcon: View {
    let name: String
    var size: CGFloat = 28
    var line: Color = Palette.ink
    var accent: Color = Palette.ink
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    /// Icons that have only one of the two layers.
    static let withoutLine: Set<String> = ["flow.spotting", "flow.heavy"]
    static let withoutAccent: Set<String> = ["flow.none"]

    var body: some View {
        ZStack {
            if !Self.withoutLine.contains(name) { layer("line", line) }
            if !Self.withoutAccent.contains(name) { layer("accent", accent) }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }

    private var side: CGFloat {
        size * min(max(scale, 0.9), 1.7)
    }

    private func layer(_ part: String, _ color: Color) -> some View {
        Image(Self.asset(name, part)).resizable().foregroundStyle(color)
    }

    static func asset(_ name: String, _ part: String) -> String {
        "Icons/\(name).\(part)"
    }
}

// MARK: - Which icon stands for what

/// Something that has its own icon and the color of its part of the log.
protocol Illustrated {
    var icon: String { get }
    var tint: Color { get }
}

extension FlowLevel: Illustrated {
    var icon: String {
        "flow.\(key)"
    }

    var tint: Color {
        Palette.period
    }
}

extension Mood: Illustrated {
    var icon: String {
        "mood.\(key)"
    }

    var tint: Color {
        Palette.mood
    }
}

extension EnergyLevel: Illustrated {
    var icon: String {
        "energy.\(key)"
    }

    var tint: Color {
        Palette.energy
    }
}

extension CervicalFluid: Illustrated {
    var icon: String {
        "fluid.\(key)"
    }

    var tint: Color {
        Palette.fertileText
    }
}

extension OvulationTest: Illustrated {
    var icon: String {
        "test.\(key)"
    }

    var tint: Color {
        Palette.fertileText
    }
}

extension PregnancyTest: Illustrated {
    var icon: String {
        "pregnancy.\(key)"
    }

    var tint: Color {
        Palette.fertileText
    }
}

extension Intimacy: Illustrated {
    var icon: String {
        "intimacy.\(key)"
    }

    var tint: Color {
        Palette.mind
    }
}

extension SymptomCategory {
    var tint: Color {
        switch self {
        case .physical: Palette.bodySigns
        case .mood: Palette.mind
        case .digestion: Palette.digestion
        case .other: Palette.fertileText
        }
    }
}

extension SymptomType: Illustrated {
    /// Symptoms someone made up themselves share the tag.
    var icon: String {
        isCustom ? "log.symptom" : "symptom.\(id)"
    }

    var tint: Color {
        category.tint
    }
}

extension BirthControlMethod: Illustrated {
    var icon: String {
        "method.\(rawValue)"
    }

    var tint: Color {
        Palette.mind
    }
}

extension LifeSituation: Illustrated {
    var icon: String {
        switch self {
        case .tracking: "mode.cycle"
        case .conceiving: "mode.conceive"
        case .pregnant: "mode.pregnant"
        case .postpartum: "mode.postpartum"
        case .perimenopause: "mode.perimenopause"
        case .noPeriods: "mode.paused"
        }
    }

    var tint: Color {
        self == .tracking ? Palette.period : Palette.fertileText
    }
}

extension CyclePhase: Illustrated {
    var icon: String {
        "phase.\(rawValue)"
    }

    var tint: Color {
        switch self {
        case .period: Palette.period
        case .follicular: Palette.digestion
        case .ovulation: Palette.fertileText
        case .luteal: Palette.mind
        }
    }

    var title: String {
        L10n.string("phase.\(rawValue)")
    }

    var explanation: String {
        L10n.string("phase.\(rawValue).about")
    }
}

extension LogSection: Illustrated {
    var icon: String {
        switch self {
        case .flow: "flow.medium"
        case .mood: "mood.happy"
        case .energy: "energy.high"
        case .pain: "log.pain"
        case .symptoms: "log.symptom"
        case .birthControl: "method.pill"
        case .cervicalFluid: "fluid.watery"
        case .ovulationTest: "test.positive"
        case .temperature: "log.temperature"
        case .pregnancyTest: "pregnancy.positive"
        case .intimacy: "intimacy.protected"
        case .sleep: "log.sleep"
        case .notes: "log.notes"
        }
    }

    var tint: Color {
        switch self {
        case .flow: Palette.period
        case .mood: Palette.mood
        case .energy: Palette.energy
        case .pain, .symptoms: Palette.bodySigns
        case .cervicalFluid, .ovulationTest, .temperature, .pregnancyTest: Palette.fertileText
        case .birthControl, .intimacy, .sleep: Palette.mind
        case .notes: Palette.inkSoft
        }
    }
}
