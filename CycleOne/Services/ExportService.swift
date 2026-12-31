//
//  ExportService.swift
//  CycleOne
//

import Foundation

/// Plain files for other apps: a spreadsheet of every day, and a calendar of the coming estimates.
enum ExportService {
    // MARK: - CSV

    static func csv(from store: CycleStore) -> String {
        let columns = [
            "date", "flow", "pain", "mood", "energy", "symptoms", "temperature", "ignored_temperature",
            "cervical_fluid", "ovulation_test", "pregnancy_test", "intimacy", "birth_control", "medications",
            "sleep", "notes",
        ]
        let header = columns.map { field(L10n.string("export.column.\($0)")) }.joined(separator: ",")
        let days = Set(store.entries.keys).union(store.doses.keys).sorted()
        let rows = days.map { day in
            cells(for: store.entry(on: day), in: store).map { field($0) }.joined(separator: ",")
        }
        // The byte order mark is what makes Excel read Japanese, Korean and Chinese correctly.
        return "\u{FEFF}" + ([header] + rows).joined(separator: "\r\n") + "\r\n"
    }

    private static func cells(for entry: DayEntry, in store: CycleStore) -> [String] {
        let yes = L10n.string("common.yes")
        return [
            entry.day.isoString,
            entry.answeredFlow?.title ?? "",
            entry.pain.map { "\($0)" } ?? "",
            entry.mood?.title ?? "",
            entry.energy?.title ?? "",
            store.symptoms(of: entry).map(\.title).joined(separator: "; "),
            entry.temperature.map { String(format: "%.2f", $0) } ?? "",
            entry.ignoresTemperature ? yes : "",
            entry.cervicalFluid?.title ?? "",
            entry.ovulationTest?.title ?? "",
            entry.pregnancyTest?.title ?? "",
            entry.intimacy?.title ?? "",
            entry.birthControlDone ? yes : "",
            store.medicationsTaken(on: entry.day).map(\.name).joined(separator: "; "),
            entry.sleepHours.map { String(format: "%.1f", $0) } ?? "",
            entry.notes,
        ]
    }

    static func field(_ value: String) -> String {
        var text = value
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
        // A leading sign makes spreadsheet apps run the text as a formula.
        if let first = text.first, "=+-@\t".contains(first) {
            text = "'" + text
        }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // MARK: - Calendar

    /// Upcoming estimates as all-day events that any calendar app can import. Nothing else from the log goes in.
    static func calendar(from store: CycleStore, includesFertility: Bool, now: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let stamp = formatter.string(from: now)

        // The ids count the coming cycles instead of naming dates. Importing a newer file then moves the
        // old events, where dates would leave them standing next to the new ones.
        func event(_ id: String, _ range: ClosedRange<CalendarDay>, _ title: String) -> [String] {
            func basic(_ day: CalendarDay) -> String {
                day.isoString.replacingOccurrences(of: "-", with: "")
            }
            return [
                "BEGIN:VEVENT",
                "UID:\(id)-\(store.settings.calendarID)@cycleone",
                "SEQUENCE:\(max(Int(now.timeIntervalSince1970 / 60), 0))",
                "DTSTAMP:\(stamp)",
                "DTSTART;VALUE=DATE:\(basic(range.lowerBound))",
                "DTEND;VALUE=DATE:\(basic(range.upperBound + 1))",
                "SUMMARY:\(title)",
                "TRANSP:TRANSPARENT",
                "END:VEVENT",
            ]
        }

        var lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//CycleOne//CycleOne//EN", "CALSCALE:GREGORIAN"]
        for (index, cycle) in store.forecast.upcoming.enumerated() {
            lines += event("period-\(index + 1)", cycle.period, L10n.string("export.calendar.period"))
            if includesFertility {
                lines += event("fertile-\(index + 1)", cycle.ovulation.window, L10n.string("export.calendar.fertile"))
            }
        }
        lines.append("END:VCALENDAR")
        return lines.joined(separator: "\r\n") + "\r\n"
    }
}
