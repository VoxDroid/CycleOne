//
//  DaySummary.swift
//  CycleOne
//

import SwiftUI

/// One thing logged on a day, with its icon and in words.
struct LoggedItem: Equatable, Identifiable {
    let section: LogSection
    let icon: String
    let tint: Color
    let text: String

    var id: String {
        section.rawValue + icon + text
    }

    /// Everything on a day except the notes, in the order of the log.
    static func items(for entry: DayEntry, in store: CycleStore) -> [LoggedItem] {
        func item(_ section: LogSection, _ value: (some Illustrated)?, _ title: String?) -> [LoggedItem] {
            guard let value, let title else { return [] }
            return [LoggedItem(section: section, icon: value.icon, tint: value.tint, text: title)]
        }
        func plain(_ section: LogSection, _ text: String?) -> [LoggedItem] {
            text.map { [LoggedItem(section: section, icon: section.icon, tint: section.tint, text: $0)] } ?? []
        }

        let flow = item(.flow, entry.answeredFlow, entry.answeredFlow.map { Self.flowText($0) })
        let mood = item(.mood, entry.mood, entry.mood?.title)
        let energy = item(.energy, entry.energy, entry.energy.map { L10n.labeled(LogSection.energy.title, $0.title) })
        let pain = plain(.pain, entry.pain.map { L10n.labeled(LogSection.pain.title, PainScale.description(of: $0)) })
        let symptoms = store.symptoms(on: entry.day).flatMap { item(.symptoms, $0, $0.title) }
        let birthControl = plain(
            .birthControl,
            entry.birthControlDone ? L10n.labeled(LogSection.birthControl.title, L10n["common.yes"]) : nil
        )
        let fluid = item(
            .cervicalFluid,
            entry.cervicalFluid,
            entry.cervicalFluid.map { L10n.labeled(LogSection.cervicalFluid.title, $0.title) }
        )
        let test = item(
            .ovulationTest,
            entry.ovulationTest,
            entry.ovulationTest.map { L10n.labeled(LogSection.ovulationTest.title, $0.title) }
        )
        let temperature = plain(.temperature, entry.temperature.map(store.settings.temperatureUnit.text))
        let pregnancy = item(
            .pregnancyTest,
            entry.pregnancyTest,
            entry.pregnancyTest.map { L10n.labeled(LogSection.pregnancyTest.title, $0.title) }
        )
        let intimacy = item(
            .intimacy,
            entry.intimacy,
            entry.intimacy.map { L10n.labeled(LogSection.intimacy.title, $0.title) }
        )
        let sleep = plain(.sleep, entry.sleepHours.map { L10n.labeled(LogSection.sleep.title, L10n.hours($0)) })
        return flow + mood + energy + pain + symptoms + birthControl + fluid + test + temperature + pregnancy
            + intimacy + sleep
    }

    private static func flowText(_ flow: FlowLevel) -> String {
        flow == .spotting ? flow.title : L10n.labeled(LogSection.flow.title, flow.title)
    }
}

/// The day picked on the calendar: where it is in the cycle, and what was logged on it.
struct DaySummary: View {
    @EnvironmentObject private var store: CycleStore
    let day: CalendarDay
    let onEdit: () -> Void

    var body: some View {
        let entry = store.entry(on: day)
        let items = LoggedItem.items(for: entry, in: store)
        Panel {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(day.longText)
                        .font(.headline)
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    if let line = Self.position(of: day, in: store) {
                        Text(line)
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
                if !items.isEmpty {
                    WrapLayout(spacing: 8) {
                        ForEach(items) { LoggedPill(icon: $0.icon, text: $0.text, tint: $0.tint) }
                    }
                }
                if !entry.notes.isEmpty {
                    Text(entry.notes)
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(store.medicationsTaken(on: day)) { medication in
                    LoggedPill(icon: "log.pill", text: medication.name, tint: Palette.mind)
                }
                // A log says what happened, so there's nothing to log on a day that hasn't come.
                if day <= store.today {
                    Button(L10n[entry.isEmpty ? "calendar.log_day" : "calendar.edit_day"], action: onEdit)
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityIdentifier("Calendar_LogButton")
                }
            }
            .padding(16)
        }
    }

    /// "Day 12 · fertile days", or what is expected on a day still to come.
    static func position(of day: CalendarDay, in store: CycleStore) -> String? {
        if store.isPredictedPeriod(day) {
            return L10n["calendar.predicted"]
        }
        guard let cycle = store.cycle(containing: day), !cycle.isPaused else { return nil }
        let isInReach = day <= max(store.today, (store.forecast.next?.periodStart ?? store.today) - 1)
        guard isInReach else {
            // Later cycles have no days logged to count from, only estimates.
            return store.isOvulation(day)
                ? L10n["today.likely_ovulation"]
                : store.isFertile(day) ? L10n["today.fertile_days"] : nil
        }
        let position = L10n.format("today.cycle_day", cycle.cycleDay(of: day))
        guard let headline = CycleSummary.headline(for: day, in: store) else { return position }
        return position + " · " + headline.text.lowercased(with: L10n.locale)
    }

    /// Everything on a day in one line, for lists and for searching.
    static func line(for entry: DayEntry, in store: CycleStore) -> String {
        let words = LoggedItem.items(for: entry, in: store).map(\.text) + [entry.notes]
        return words.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
