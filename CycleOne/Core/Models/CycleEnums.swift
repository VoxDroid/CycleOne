//
//  CycleEnums.swift
//  CycleOne
//

import Foundation

// Raw values are stored in Core Data and in backups. Never renumber them.

enum FlowLevel: Int16, CaseIterable, Identifiable {
    case none = 0
    case spotting = 4
    case light = 1
    case medium = 2
    case heavy = 3

    var id: Int16 {
        rawValue
    }

    /// Spotting is light bleeding outside a period, so it never starts or extends one.
    var isBleeding: Bool {
        self == .light || self == .medium || self == .heavy
    }

    /// Position from no flow to heavy, since the raw values aren't in order.
    var intensity: Int {
        switch self {
        case .none: 0
        case .spotting: 1
        case .light: 2
        case .medium: 3
        case .heavy: 4
        }
    }

    var key: String {
        switch self {
        case .none: "none"
        case .spotting: "spotting"
        case .light: "light"
        case .medium: "medium"
        case .heavy: "heavy"
        }
    }

    var title: String {
        L10n.string("flow.\(key)")
    }
}

enum Mood: Int16, CaseIterable, Identifiable {
    case happy = 0
    case calm = 5
    case neutral = 1
    case sad = 2
    case anxious = 3
    case angry = 4

    var id: Int16 {
        rawValue
    }

    var key: String {
        switch self {
        case .happy: "happy"
        case .calm: "calm"
        case .neutral: "neutral"
        case .sad: "sad"
        case .anxious: "anxious"
        case .angry: "angry"
        }
    }

    var title: String {
        L10n.string("mood.\(key)")
    }
}

enum EnergyLevel: Int16, CaseIterable, Identifiable {
    case low = 0
    case medium = 1
    case high = 2

    var id: Int16 {
        rawValue
    }

    var key: String {
        switch self {
        case .low: "low"
        case .medium: "medium"
        case .high: "high"
        }
    }

    var title: String {
        L10n.string("energy.\(key)")
    }
}

enum CervicalFluid: Int16, CaseIterable, Identifiable {
    case dry = 1
    case sticky = 2
    case creamy = 3
    case watery = 4
    case eggWhite = 5

    var id: Int16 {
        rawValue
    }

    var key: String {
        switch self {
        case .dry: "dry"
        case .sticky: "sticky"
        case .creamy: "creamy"
        case .watery: "watery"
        case .eggWhite: "egg_white"
        }
    }

    var title: String {
        L10n.string("fluid.\(key)")
    }
}

enum OvulationTest: Int16, CaseIterable, Identifiable {
    case negative = 1
    case positive = 2

    var id: Int16 {
        rawValue
    }

    var key: String {
        self == .negative ? "negative" : "positive"
    }

    var title: String {
        L10n.string("ovulation_test.\(key)")
    }
}

enum PregnancyTest: Int16, CaseIterable, Identifiable {
    case negative = 1
    case positive = 2

    var id: Int16 {
        rawValue
    }

    var key: String {
        self == .negative ? "negative" : "positive"
    }

    var title: String {
        L10n.string("pregnancy_test.\(key)")
    }
}

enum Intimacy: Int16, CaseIterable, Identifiable {
    case protected = 1
    case unprotected = 2
    case solo = 3

    var id: Int16 {
        rawValue
    }

    var key: String {
        switch self {
        case .protected: "protected"
        case .unprotected: "unprotected"
        case .solo: "solo"
        }
    }

    var title: String {
        L10n.string("intimacy.\(key)")
    }
}
