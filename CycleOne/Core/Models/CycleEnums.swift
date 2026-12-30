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

    var icon: String {
        switch self {
        case .low: "battery.25percent"
        case .medium: "battery.50percent"
        case .high: "battery.100percent"
        }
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

/// The parts of the daily log. Everything except flow can be switched off in Settings.
enum LogSection: String, CaseIterable, Identifiable {
    case flow
    case pain
    case mood
    case energy
    case symptoms
    case temperature
    case cervicalFluid = "cervical_fluid"
    case ovulationTest = "ovulation_test"
    case intimacy
    case sleep
    case notes

    var id: String {
        rawValue
    }

    var title: String {
        L10n.string("section.\(rawValue)")
    }

    /// What a new install shows. The rest is one switch away, so the log stays short.
    static let shownByDefault: Set<LogSection> = [.flow, .pain, .mood, .energy, .symptoms, .notes]
}

enum SymptomCategory: String, CaseIterable, Identifiable {
    case physical = "Physical"
    case mood = "Mood & Mental"
    case digestion = "Digestion"
    case other = "Other"

    var id: String {
        rawValue
    }

    var key: String {
        switch self {
        case .physical: "physical"
        case .mood: "mood"
        case .digestion: "digestion"
        case .other: "other"
        }
    }

    var title: String {
        L10n.string("symptom.category.\(key)")
    }

    static func stored(_ rawValue: String?) -> SymptomCategory {
        rawValue.flatMap(SymptomCategory.init(rawValue:)) ?? .other
    }
}

struct SymptomType: Identifiable, Hashable {
    let id: String
    /// English name, stored with each entry so an old log still reads right if a symptom goes away.
    let name: String
    let category: SymptomCategory
    var isCustom = false

    var title: String {
        isCustom ? name : L10n.string("symptom.\(id)", default: name)
    }

    static let builtIn: [SymptomType] = [
        SymptomType(id: "cramps", name: "Cramps", category: .physical),
        SymptomType(id: "bloating", name: "Bloating", category: .physical),
        SymptomType(id: "headache", name: "Headache", category: .physical),
        SymptomType(id: "migraine", name: "Migraine", category: .physical),
        SymptomType(id: "acne", name: "Acne", category: .physical),
        SymptomType(id: "breast_tenderness", name: "Breast Tenderness", category: .physical),
        SymptomType(id: "back_pain", name: "Back Pain", category: .physical),
        SymptomType(id: "joint_pain", name: "Joint Pain", category: .physical),
        SymptomType(id: "dizziness", name: "Dizziness", category: .physical),
        SymptomType(id: "hot_flashes", name: "Hot Flashes", category: .physical),
        SymptomType(id: "mood_swings", name: "Mood Swings", category: .mood),
        SymptomType(id: "irritability", name: "Irritability", category: .mood),
        SymptomType(id: "fatigue", name: "Fatigue", category: .mood),
        SymptomType(id: "brain_fog", name: "Brain Fog", category: .mood),
        SymptomType(id: "tearfulness", name: "Tearfulness", category: .mood),
        SymptomType(id: "nausea", name: "Nausea", category: .digestion),
        SymptomType(id: "constipation", name: "Constipation", category: .digestion),
        SymptomType(id: "diarrhea", name: "Diarrhea", category: .digestion),
        SymptomType(id: "cravings", name: "Cravings", category: .other),
        SymptomType(id: "insomnia", name: "Insomnia", category: .other),
        SymptomType(id: "night_sweats", name: "Night Sweats", category: .other),
        SymptomType(id: "sex_drive", name: "Higher Sex Drive", category: .other),
    ]
}
