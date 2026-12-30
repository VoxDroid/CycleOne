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
            "date", "flow", "pain", "mood", "energy", "symptoms", "temperature",
            "cervical_fluid", "ovulation_test", "intimacy", "sleep", "notes",
        ]
        let header = columns.map { field(L10n.string("export.column.\($0)")) }.joined(separator: ",")
        let rows = store.entries.values.sorted { $0.day < $1.day }.map { entry in
            [
                entry.day.isoString,
                entry.flow.title,
                "\(entry.pain)",
                entry.mood?.title ?? "",
                entry.energy?.title ?? "",
                store.symptoms(on: entry.day).map(\.title).joined(separator: "; "),
                entry.temperature.map { String(format: "%.2f", $0) } ?? "",
                entry.cervicalFluid?.title ?? "",
                entry.ovulationTest?.title ?? "",
                entry.intimacy?.title ?? "",
                entry.sleepHours.map { String(format: "%.1f", $0) } ?? "",
                entry.notes,
            ].map { field($0) }.joined(separator: ",")
        }
        // The byte order mark is what makes Excel read Japanese, Korean and Chinese correctly.
        return "\u{FEFF}" + ([header] + rows).joined(separator: "\r\n") + "\r\n"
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

        func event(_ kind: String, _ range: ClosedRange<CalendarDay>, _ title: String) -> [String] {
            func basic(_ day: CalendarDay) -> String {
                day.isoString.replacingOccurrences(of: "-", with: "")
            }
            return [
                "BEGIN:VEVENT",
                "UID:\(kind)-\(basic(range.lowerBound))@cycleone",
                "DTSTAMP:\(stamp)",
                "DTSTART;VALUE=DATE:\(basic(range.lowerBound))",
                "DTEND;VALUE=DATE:\(basic(range.upperBound + 1))",
                "SUMMARY:\(title)",
                "TRANSP:TRANSPARENT",
                "END:VEVENT",
            ]
        }

        var lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//CycleOne//CycleOne//EN", "CALSCALE:GREGORIAN"]
        for cycle in store.forecast.upcoming {
            lines += event("period", cycle.period, L10n.string("export.calendar.period"))
            if includesFertility {
                lines += event("fertile", cycle.fertileWindow, L10n.string("export.calendar.fertile"))
            }
        }
        lines.append("END:VCALENDAR")
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    // MARK: - Files

    static func write(_ text: String, name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try Data(text.utf8).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}
