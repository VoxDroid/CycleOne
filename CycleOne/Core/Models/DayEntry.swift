//
//  DayEntry.swift
//  CycleOne
//

import Foundation

/// Everything logged for one day, as a plain value. Views and calculations use this and never touch Core Data.
struct DayEntry: Equatable, Identifiable {
    let day: CalendarDay
    var flow: FlowLevel = .none
    /// "No flow" was picked, which says more than leaving the question open.
    var saidNoFlow = false
    /// 0 to 10. `nil` when it wasn't answered.
    var pain: Int?
    var mood: Mood?
    var energy: EnergyLevel?
    var symptoms: Set<String> = []
    /// Degrees Celsius.
    var temperature: Double?
    /// Taken while ill, after a short night or at another hour, so the estimates skip it.
    var ignoresTemperature = false
    var cervicalFluid: CervicalFluid?
    var ovulationTest: OvulationTest?
    var pregnancyTest: PregnancyTest?
    var intimacy: Intimacy?
    /// The pill was taken, or the patch, ring or injection was dealt with.
    var birthControlDone = false
    var sleepHours: Double?
    var notes = ""

    static let notesLimit = 500

    var id: CalendarDay {
        day
    }

    /// Nothing was recorded, so there's nothing to keep.
    var isEmpty: Bool {
        self == DayEntry(day: day)
    }

    /// The flow someone picked, with "none" apart from "not answered".
    var answeredFlow: FlowLevel? {
        get { flow == .none && !saidNoFlow ? nil : flow }
        set {
            flow = newValue ?? FlowLevel.none
            saidNoFlow = newValue == FlowLevel.none
        }
    }

    var observation: DayObservation {
        DayObservation(
            day: day,
            isBleeding: flow.isBleeding,
            isHeavyBleeding: flow == .medium || flow == .heavy,
            isSpotting: flow == .spotting,
            saidNoFlow: saidNoFlow,
            temperature: ignoresTemperature ? nil : temperature,
            hasPositiveOvulationTest: ovulationTest == .positive
        )
    }

    // MARK: - Putting two together

    /// Takes over what changed between two versions of a day and leaves the rest alone, so an edit that was open
    /// for a while can't undo something saved in the meantime.
    func applying(changesFrom before: DayEntry, to after: DayEntry) -> DayEntry {
        var result = self
        func carry(_ field: WritableKeyPath<DayEntry, some Equatable>) {
            if before[keyPath: field] != after[keyPath: field] {
                result[keyPath: field] = after[keyPath: field]
            }
        }
        carry(\.answeredFlow)
        carry(\.pain)
        carry(\.mood)
        carry(\.energy)
        carry(\.temperature)
        carry(\.ignoresTemperature)
        carry(\.cervicalFluid)
        carry(\.ovulationTest)
        carry(\.pregnancyTest)
        carry(\.intimacy)
        carry(\.birthControlDone)
        carry(\.sleepHours)
        carry(\.notes)
        result.symptoms.formUnion(after.symptoms.subtracting(before.symptoms))
        result.symptoms.subtract(before.symptoms.subtracting(after.symptoms))
        return result
    }

    /// Takes over from another app only what is missing here.
    func filled(from theirs: DayEntry) -> DayEntry {
        var result = theirs.merged(with: self)
        result.answeredFlow = answeredFlow ?? theirs.answeredFlow
        result.pain = pain ?? theirs.pain
        result.ignoresTemperature = temperature == nil ? theirs.ignoresTemperature : ignoresTemperature
        result.notes = notes.isEmpty ? theirs.notes : notes
        return result
    }

    /// Joins two logs of the same day without losing either. CycleOne 1.0 could store a day twice.
    func merged(with other: DayEntry) -> DayEntry {
        var result = self
        if other.flow.intensity > flow.intensity {
            result.flow = other.flow
        }
        result.saidNoFlow = result.flow == .none && (saidNoFlow || other.saidNoFlow)
        result.pain = [pain, other.pain].compactMap { $0 }.max()
        result.mood = other.mood ?? mood
        result.energy = other.energy ?? energy
        result.symptoms.formUnion(other.symptoms)
        result.temperature = other.temperature ?? temperature
        result.ignoresTemperature = ignoresTemperature || other.ignoresTemperature
        result.cervicalFluid = other.cervicalFluid ?? cervicalFluid
        result.ovulationTest = other.ovulationTest ?? ovulationTest
        result.pregnancyTest = other.pregnancyTest ?? pregnancyTest
        result.intimacy = other.intimacy ?? intimacy
        result.birthControlDone = birthControlDone || other.birthControlDone
        result.sleepHours = other.sleepHours ?? sleepHours
        let texts = [notes, other.notes].filter { !$0.isEmpty }
        result.notes = String((texts.first == texts.last ? Array(texts.prefix(1)) : texts).joined(separator: "\n")
            .prefix(Self.notesLimit))
        return result
    }
}

enum TemperatureUnit: String, CaseIterable, Identifiable {
    case celsius
    case fahrenheit

    var id: String {
        rawValue
    }

    var symbol: String {
        self == .celsius ? "°C" : "°F"
    }

    func value(fromCelsius celsius: Double) -> Double {
        self == .celsius ? celsius : celsius * 9 / 5 + 32
    }

    func celsius(from value: Double) -> Double {
        self == .celsius ? value : (value - 32) * 5 / 9
    }

    /// Readings outside this are typing mistakes, not body temperatures.
    static let plausibleCelsius = 34.0 ... 42.0

    /// Reads what someone typed, with either a comma or a point. `nil` when it can't be a body temperature.
    func parse(_ text: String) -> Double? {
        let normalized = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let number = Double(normalized) else { return nil }
        let degrees = celsius(from: number)
        return Self.plausibleCelsius.contains(degrees) ? degrees : nil
    }

    func text(_ celsius: Double) -> String {
        L10n.number(value(fromCelsius: celsius), decimals: 2) + " " + symbol
    }
}
