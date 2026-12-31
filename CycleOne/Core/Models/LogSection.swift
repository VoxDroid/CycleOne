//
//  LogSection.swift
//  CycleOne
//

import Foundation

/// The parts of the daily log. Everything except flow can be switched off in Settings.
enum LogSection: String, CaseIterable, Identifiable {
    case flow
    case mood
    case energy
    case pain
    case symptoms
    case birthControl = "birth_control"
    case cervicalFluid = "cervical_fluid"
    case ovulationTest = "ovulation_test"
    case temperature
    case pregnancyTest = "pregnancy_test"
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

    /// The ones that say something about ovulation.
    static let fertilitySigns: Set<LogSection> = [.cervicalFluid, .ovulationTest, .temperature]

    /// Birth control shows by itself once a method is picked, so it has no switch.
    static let optional = allCases.filter { $0 != .flow && $0 != .birthControl }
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
    /// Taken out of the picker by the user. Days it was logged on keep it.
    var isArchived = false

    var title: String {
        isCustom ? name : L10n.string("symptom.\(id)", default: name)
    }

    static let builtIn: [SymptomType] = [
        SymptomType(id: "cramps", name: "Cramps", category: .physical),
        SymptomType(id: "back_pain", name: "Back Pain", category: .physical),
        SymptomType(id: "headache", name: "Headache", category: .physical),
        SymptomType(id: "migraine", name: "Migraine", category: .physical),
        SymptomType(id: "breast_tenderness", name: "Breast Tenderness", category: .physical),
        SymptomType(id: "bloating", name: "Bloating", category: .physical),
        SymptomType(id: "acne", name: "Acne", category: .physical),
        SymptomType(id: "pelvic_pain", name: "Pelvic Pain", category: .physical),
        SymptomType(id: "leg_pain", name: "Leg Pain", category: .physical),
        SymptomType(id: "joint_pain", name: "Joint Pain", category: .physical),
        SymptomType(id: "clots", name: "Blood Clots", category: .physical),
        SymptomType(id: "dizziness", name: "Dizziness", category: .physical),
        SymptomType(id: "hot_flashes", name: "Hot Flashes", category: .physical),
        SymptomType(id: "heart_racing", name: "Racing Heart", category: .physical),
        SymptomType(id: "vaginal_dryness", name: "Vaginal Dryness", category: .physical),
        SymptomType(id: "fatigue", name: "Fatigue", category: .mood),
        SymptomType(id: "mood_swings", name: "Mood Swings", category: .mood),
        SymptomType(id: "irritability", name: "Irritability", category: .mood),
        SymptomType(id: "tearfulness", name: "Tearfulness", category: .mood),
        SymptomType(id: "brain_fog", name: "Brain Fog", category: .mood),
        SymptomType(id: "nausea", name: "Nausea", category: .digestion),
        SymptomType(id: "constipation", name: "Constipation", category: .digestion),
        SymptomType(id: "diarrhea", name: "Diarrhea", category: .digestion),
        SymptomType(id: "cravings", name: "Cravings", category: .digestion),
        SymptomType(id: "insomnia", name: "Insomnia", category: .other),
        SymptomType(id: "night_sweats", name: "Night Sweats", category: .other),
        SymptomType(id: "sex_drive", name: "Higher Sex Drive", category: .other),
    ]
}
