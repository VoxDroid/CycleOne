//
//  LogFields.swift
//  CycleOne
//

import SwiftUI

/// Eleven bars from 0 to 10. Tap one or slide along them, and tap the same one again to clear it.
struct PainScale: View {
    @Binding var pain: Int?

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { proxy in
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(0 ... 10, id: \.self) { level in
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isFilled(level) ? Palette.bodySigns : Palette.sunken)
                            .frame(height: 16 + CGFloat(level) * 3)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
                .contentShape(.rect)
                .onTapGesture { point in
                    let level = Self.level(at: point.x, width: proxy.size.width)
                    pain = pain == level ? nil : level
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 10).onChanged { drag in
                        // Up and down is scrolling.
                        guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                        pain = Self.level(at: drag.location.x, width: proxy.size.width)
                    }
                )
            }
            .frame(height: 48)
            HStack {
                Text(L10n["pain.none"])
                Spacer()
                Text(L10n["pain.worst"])
            }
            .font(.caption)
            .foregroundStyle(Palette.inkSoft)
        }
        .sensoryFeedback(.selection, trigger: pain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LogSection.pain.title)
        .accessibilityValue(Self.description(of: pain))
        .accessibilityAdjustableAction { pain = Self.stepped(from: pain, direction: $0) }
        .accessibilityAction(named: Text(L10n["log.clear"])) { pain = nil }
        .accessibilityIdentifier("Log_Pain")
    }

    private func isFilled(_ level: Int) -> Bool {
        pain.map { level <= $0 } ?? false
    }

    static func level(at position: CGFloat, width: CGFloat) -> Int {
        Int(position / max(width, 1) * 11).limited(to: 0 ... 10)
    }

    static func stepped(from pain: Int?, direction: AccessibilityAdjustmentDirection) -> Int {
        guard let pain else { return 0 }
        return (direction == .increment ? pain + 1 : pain - 1).limited(to: 0 ... 10)
    }

    /// The usual reading of the 0 to 10 scale: 1–3 mild, 4–6 moderate, 7–10 severe.
    static func description(of pain: Int?) -> String {
        guard let pain else { return L10n["log.not_logged"] }
        return switch pain {
        case 0: L10n["pain.none"]
        case 1 ... 3: L10n.format("pain.mild", pain)
        case 4 ... 6: L10n.format("pain.moderate", pain)
        default: L10n.format("pain.severe", pain)
        }
    }
}

struct TemperatureField: View {
    @Binding var celsius: Double?
    @Binding var isIgnored: Bool
    let unit: TemperatureUnit
    /// What the day held before anyone typed. A typing mistake falls back to it instead of clearing it.
    @State private var saved: Double?
    @State private var text: String

    init(celsius: Binding<Double?>, isIgnored: Binding<Bool>, unit: TemperatureUnit) {
        _celsius = celsius
        _isIgnored = isIgnored
        self.unit = unit
        _saved = State(initialValue: celsius.wrappedValue)
        _text = State(initialValue: celsius.wrappedValue
            .map { L10n.number(unit.value(fromCelsius: $0), decimals: 2) } ?? "")
    }

    private var isMistyped: Bool {
        !text.isEmpty && unit.parse(text) == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField(L10n["log.temperature_placeholder"], text: $text)
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                    .keyboardType(.decimalPad)
                    .accessibilityLabel(LogSection.temperature.title)
                    .accessibilityIdentifier("Log_Temperature")
                Text(unit.symbol)
                    .foregroundStyle(Palette.inkSoft)
            }
            .padding(12)
            .background(Palette.sunken, in: .rect(cornerRadius: 12, style: .continuous))
            Text(L10n[isMistyped ? "log.temperature_invalid" : "log.temperature_hint"])
                .font(.footnote)
                .foregroundStyle(isMistyped ? Palette.danger : Palette.inkSoft)
            if celsius != nil {
                Toggle(L10n["log.ignore_temperature"], isOn: $isIgnored)
                    .font(.subheadline)
                    .accessibilityIdentifier("Log_IgnoreTemperature")
            }
        }
        .onChange(of: text) { _, newText in
            celsius = newText.isEmpty ? nil : unit.parse(newText) ?? saved
            if celsius == nil { isIgnored = false }
        }
    }
}

struct SleepStepper: View {
    @Binding var hours: Double?

    var body: some View {
        Stepper {
            Text(hours.map { L10n.hours($0) } ?? L10n["log.not_logged"])
                .foregroundStyle(hours == nil ? Palette.inkSoft : Palette.ink)
        } onIncrement: {
            hours = Self.changed(hours, by: 0.5)
        } onDecrement: {
            hours = Self.changed(hours, by: -0.5)
        }
        .accessibilityIdentifier("Log_Sleep")
    }

    /// Starts from 7 hours and goes back to "not logged" at the bottom.
    static func changed(_ hours: Double?, by step: Double) -> Double? {
        guard let hours else { return 7 }
        let next = min(hours + step, 16)
        return next <= 0 ? nil : next
    }
}

struct NotesField: View {
    @Binding var notes: String

    var body: some View {
        TextField(L10n["log.notes_placeholder"], text: $notes, axis: .vertical)
            .lineLimit(3 ... 10)
            .padding(12)
            .background(Palette.sunken, in: .rect(cornerRadius: 12, style: .continuous))
            .accessibilityLabel(LogSection.notes.title)
            .accessibilityIdentifier("Log_Notes")
            .onChange(of: notes) { _, text in
                notes = String(text.prefix(DayEntry.notesLimit))
            }
    }
}
