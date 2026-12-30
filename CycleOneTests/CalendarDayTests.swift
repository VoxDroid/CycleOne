//
//  CalendarDayTests.swift
//  CycleOneTests
//

@testable import CycleOne
import XCTest

@MainActor
final class CalendarDayTests: XCTestCase {
    private let manila = TimeZone(secondsFromGMT: 8 * 3600) ?? .gmt
    private let losAngeles = TimeZone(identifier: "America/Los_Angeles") ?? .gmt

    private func gregorian(_ zone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    func testMatchesFoundationAcrossTwoHundredYears() throws {
        let calendar = gregorian(.gmt)
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 1900, month: 1, day: 1)))
        for step in stride(from: 0, to: 73000, by: 37) {
            let date = try XCTUnwrap(calendar.date(byAdding: .day, value: step, to: start))
            let expected = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
            let day = CalendarDay(date, timeZone: .gmt)
            XCTAssertEqual(day.components.year, expected.year)
            XCTAssertEqual(day.components.month, expected.month)
            XCTAssertEqual(day.components.day, expected.day)
            XCTAssertEqual(day.weekday, expected.weekday)
            XCTAssertEqual(
                CalendarDay(year: day.components.year, month: day.components.month, day: day.components.day),
                day
            )
        }
    }

    func testDaysBeforeYearZeroStillRoundTrip() {
        let day = CalendarDay(year: -401, month: 2, day: 28)
        XCTAssertEqual(day.components.year, -401)
        XCTAssertEqual((day + 1).components.month, 3)
    }

    func testTheSameMomentIsADifferentDayInAnotherZone() throws {
        let calendar = gregorian(manila)
        let morning = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 7)))
        XCTAssertEqual(CalendarDay(morning, timeZone: manila).isoString, "2026-12-31")
        XCTAssertEqual(CalendarDay(morning, timeZone: losAngeles).isoString, "2026-12-30")
    }

    func testAnOldMidnightKeepsItsDayAfterAFlight() throws {
        let calendar = gregorian(manila)
        let midnight = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10)))
        XCTAssertEqual(CalendarDay(legacyMidnight: midnight, timeZone: manila).isoString, "2026-03-10")
        XCTAssertEqual(
            CalendarDay(legacyMidnight: midnight, timeZone: XCTUnwrap(TimeZone(identifier: "Europe/London"))).isoString,
            "2026-03-10"
        )
    }

    func testMidnightSurvivesClockChanges() {
        // Clocks went forward in Los Angeles on 8 March 2026.
        for number in CalendarDay(year: 2026, month: 3, day: 6).number ... CalendarDay(year: 2026, month: 3, day: 10)
            .number
        {
            let day = CalendarDay(number: number)
            XCTAssertEqual(CalendarDay(day.midnight(in: losAngeles), timeZone: losAngeles), day)
            XCTAssertEqual(CalendarDay(day.date(in: losAngeles), timeZone: losAngeles), day)
        }
    }

    func testIsoStrings() {
        XCTAssertEqual(CalendarDay(isoString: "2024-02-29")?.isoString, "2024-02-29")
        for bad in ["2025-02-29", "2025-13-01", "2025-00-10", "2025-01-32", "today", "2025-1-1", ""] {
            XCTAssertNil(CalendarDay(isoString: bad), bad)
        }
    }

    func testMonthArithmeticCrossesYears() {
        let december = CalendarMonth(year: 2026, month: 12)
        XCTAssertEqual(december.adding(1), CalendarMonth(year: 2027, month: 1))
        XCTAssertEqual(december.adding(-12), CalendarMonth(year: 2025, month: 12))
        XCTAssertEqual(CalendarMonth(year: 2026, month: 1).adding(-1), CalendarMonth(year: 2025, month: 12))
        XCTAssertLessThan(CalendarMonth(year: 2026, month: 1), december)
        XCTAssertEqual(CalendarMonth(year: 2024, month: 2).days.count, 29)
        XCTAssertEqual(CalendarMonth(containing: CalendarDay(year: 2026, month: 5, day: 9)).month, 5)
    }

    func testWeeksStartOnTheAskedWeekday() {
        // 1 January 2027 is a Friday.
        let january = CalendarMonth(year: 2027, month: 1)
        let fromSunday = january.weeks(firstWeekday: 1)
        XCTAssertEqual(fromSunday[0].prefix(5).compactMap(\.self).count, 0)
        XCTAssertEqual(fromSunday[0][5], january.firstDay)
        XCTAssertEqual(january.weeks(firstWeekday: 2)[0][4], january.firstDay)
        XCTAssertTrue(fromSunday.allSatisfy { $0.count == 7 })
        XCTAssertEqual(fromSunday.joined().compactMap(\.self), january.days)
    }
}
