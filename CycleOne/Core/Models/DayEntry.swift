//
//  DayEntry.swift
//  CycleOne
//

import Foundation

/// Everything logged for one day, as a plain value. Views and calculations use this and never touch Core Data.
struct DayEntry: Equatable, Identifiable {
    let day: CalendarDay
    var flow: FlowLevel = .none
    var pain = 0
    var mood: Mood?
    var energy: EnergyLevel?
    var symptoms: Set<String> = []
    /// Degrees Celsius.
    var temperature: Double?
    var cervicalFluid: CervicalFluid?
    var ovulationTest: OvulationTest?
    var intimacy: Intimacy?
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

    var observation: DayObservation {
        DayObservation(
            day: day,
            isBleeding: flow.isBleeding,
            isHeavyBleeding: flow == .medium || flow == .heavy,
            temperature: temperature,
            hasPositiveOvulationTest: ovulationTest == .positive
        )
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
