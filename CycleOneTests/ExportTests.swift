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
            entry.cervicalFluid = .creamy
            entry.ovulationTest = .negative
            entry.intimacy = .solo
            entry.sleepHours = 6.5
            entry.notes = "Said \"ouch\",\nthen slept"
        }
        world.log(daysAgo: 0) { $0.flow = .spotting }

        let lines = ExportService.csv(from: world.store).components(separatedBy: "\r\n")
        XCTAssertEqual(lines.count, 4)
        XCTAssertTrue(lines[0].hasPrefix("\u{FEFF}\"Date\",\"Flow\",\"Pain (0-10)\""))
        XCTAssertEqual(
            lines[1],
            "\"2026-06-14\",\"Heavy\",\"7\",\"Sad\",\"Low\",\"Acne; Cramps\",\"36.50\",\"Creamy\",\"Negative\","
                + "\"Solo\",\"6.5\",\"Said \"\"ouch\"\", then slept\""
        )
        XCTAssertEqual(lines[2], "\"2026-06-15\",\"Spotting\",\"0\",\"\",\"\",\"\",\"\",\"\",\"\",\"\",\"\",\"\"")
        XCTAssertEqual(lines[3], "")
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
        XCTAssertEqual(plain.components(separatedBy: "BEGIN:VEVENT").count - 1, 6)
        // Five days starting 3 July. An all-day event ends on the day after its last.
        XCTAssertTrue(plain.contains("DTSTAMP:19700101T000000Z\r\nDTSTART;VALUE=DATE:20260703\r\n"))
        XCTAssertTrue(plain.contains("DTEND;VALUE=DATE:20260708\r\nSUMMARY:Period (estimate)"))
        XCTAssertFalse(plain.contains("Fertile"))
        XCTAssertFalse(plain.contains("private words"))

        let full = ExportService.calendar(from: world.store, includesFertility: true, now: now)
        XCTAssertEqual(full.components(separatedBy: "BEGIN:VEVENT").count - 1, 12)
        XCTAssertTrue(full.contains("UID:fertile-20260614@cycleone"))
    }

    func testFilesHoldWhatWasWritten() throws {
        let url = try ExportService.write("días", name: "CycleOneTests.txt")
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "días")

        world.logPeriods(startingDaysAgo: [10])
        XCTAssertEqual(ExportView.csvFile(for: world.store)?.lastPathComponent, "CycleOne 2026-06-15.csv")
        XCTAssertEqual(
            ExportView.calendarFile(for: world.store, includesFertility: false)?.lastPathComponent,
            "CycleOne.ics"
        )
    }
}
