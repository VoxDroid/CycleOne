//
//  ExportTests.swift
//  CycleOneTests
//

@testable import CycleOne
import XCTest

@MainActor
final class ExportServiceTests: XCTestCase {
    private var world = TestWorld()

    override func setUp() async throws {
        world = TestWorld()
    }

    func testSpreadsheetHasARowForEachDay() {
        world.log(daysAgo: 1) { entry in
            entry.flow = .heavy
            entry.pain = 7
            entry.mood = .sad
            entry.energy = .low
            entry.symptoms = ["cramps", "acne"]
            entry.temperature = 36.5
            entry.ignoresTemperature = true
            entry.cervicalFluid = .creamy
            entry.ovulationTest = .negative
            entry.pregnancyTest = .negative
            entry.intimacy = .solo
            entry.birthControlDone = true
            entry.sleepHours = 6.5
            entry.notes = "Said \"ouch\",\nthen slept"
        }
        world.log(daysAgo: 0) { $0.flow = .spotting }
        // A day with nothing but a pill on it is still a day in the log.
        let iron = MedicationItem(id: UUID(), name: "Iron")
        world.store.saveMedication(iron)
        world.store.toggleTaken(iron, on: TestWorld.today - 9)

        let lines = ExportService.csv(from: world.store).components(separatedBy: "\r\n")
        XCTAssertEqual(lines.count, 5)
        XCTAssertTrue(lines[0].hasPrefix("\u{FEFF}\"Date\",\"Flow\",\"Pain (0-10)\""))
        XCTAssertEqual(CSVReader.rows(in: lines[0])[0].count, 16)
        XCTAssertEqual(CSVReader.rows(in: lines[1]), [
            ["2026-06-06"] + Array(repeating: "", count: 12) + ["Iron", "", ""],
        ])
        XCTAssertEqual(CSVReader.rows(in: lines[2]), [[
            "2026-06-14", "Heavy", "7", "Sad", "Low", "Acne; Cramps", "36.50", "Yes", "Creamy", "Negative",
            "Negative", "Solo", "Yes", "", "6.5", "Said \"ouch\", then slept",
        ]])
        // What nobody answered stays empty instead of turning into a zero.
        XCTAssertEqual(CSVReader.rows(in: lines[3]), [["2026-06-15", "Spotting"] + Array(repeating: "", count: 14)])
        XCTAssertEqual(lines[4], "")
    }

    func testNotesCannotBecomeFormulas() {
        XCTAssertEqual(ExportService.field("=1+1"), "\"'=1+1\"")
        XCTAssertEqual(ExportService.field("-5"), "\"'-5\"")
        XCTAssertEqual(ExportService.field("a=1"), "\"a=1\"")
        XCTAssertEqual(ExportService.field("a\r\nb\rc"), "\"a b c\"")
    }

    func testCalendarHoldsOnlyDates() {
        world.logPeriods(startingDaysAgo: [38, 10])
        world.log(daysAgo: 0) { $0.notes = "private words" }
        let now = Date(timeIntervalSince1970: 0)

        let plain = ExportService.calendar(from: world.store, includesFertility: false, now: now)
        XCTAssertTrue(plain.hasPrefix("BEGIN:VCALENDAR\r\nVERSION:2.0\r\n"))
        XCTAssertTrue(plain.hasSuffix("END:VCALENDAR\r\n"))
        XCTAssertEqual(plain.components(separatedBy: "BEGIN:VEVENT").count - 1, 13)
        // Five days starting 3 July. An all-day event ends on the day after its last.
        XCTAssertTrue(plain.contains("DTSTAMP:19700101T000000Z\r\nDTSTART;VALUE=DATE:20260703\r\n"))
        XCTAssertTrue(plain.contains("DTEND;VALUE=DATE:20260708\r\nSUMMARY:Period (estimate)"))
        XCTAssertFalse(plain.contains("Fertile"))
        XCTAssertFalse(plain.contains("private words"))

        // A file made later has the same ids and a higher number, so calendars move the old events.
        let later = ExportService.calendar(
            from: world.store, includesFertility: false, now: Date(timeIntervalSince1970: 86400)
        )
        let mine = world.settings.calendarID
        XCTAssertTrue(later.contains("UID:period-1-\(mine)@cycleone\r\nSEQUENCE:1440\r\n"))
        // Two people can share theirs with the same partner.
        XCTAssertNotEqual(TestWorld().settings.calendarID, mine)
        XCTAssertEqual(AppSettings(defaults: world.defaults).calendarID, mine)

        let full = ExportService.calendar(from: world.store, includesFertility: true, now: now)
        XCTAssertEqual(full.components(separatedBy: "BEGIN:VEVENT").count - 1, 26)
        XCTAssertTrue(full.contains("UID:fertile-1-\(mine)@cycleone\r\nSEQUENCE:0\r\n"))
    }

    func testSharedFilesAreCleanedUp() throws {
        let url = try TemporaryFiles.write(Data("días".utf8), name: "CycleOneTests.txt")
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "días")
        world.logPeriods(startingDaysAgo: [10])
        XCTAssertEqual(try ExportView.csvFile(for: world.store).lastPathComponent, "CycleOne 2026-06-15.csv")
        let calendar = try ExportView.calendarFile(for: world.store, includesFertility: false)
        XCTAssertEqual(calendar.lastPathComponent, "CycleOne.ics")
        TemporaryFiles.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: calendar.path))
    }
}
