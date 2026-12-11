import XCTest
@testable import sleeptongshu

final class SleepTrendWindowTests: XCTestCase {
    func testSevenCalendarDatesStayFixedEvenWhenThereAreNoRecords() throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12)))
        let window = SleepTrendWindow(days: 7, now: now, calendar: calendar)
        XCTAssertEqual(window.dates.map { calendar.component(.day, from: $0) }, [4, 5, 6, 7, 8, 9, 10])
        XCTAssertEqual(window.axisDates, window.dates)
        XCTAssertTrue(window.contains(now)); XCTAssertFalse(window.contains(window.end))
        XCTAssertEqual(calendar.component(.day, from: window.end), 11)
    }
    func testThirtyDaysCrossMonthAndDaylightSavingWithoutDuplicateDates() throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 8, hour: 12)))
        let window = SleepTrendWindow(days: 30, now: now, calendar: calendar)
        XCTAssertEqual(window.dates.count, 30); XCTAssertEqual(Set(window.dates).count, 30)
        XCTAssertEqual(calendar.component(.day, from: window.start), 10)
        XCTAssertEqual(calendar.component(.month, from: window.start), 10)
        XCTAssertEqual(window.axisDates.last, window.dates.last)
        for (a, b) in zip(window.dates, window.dates.dropFirst()) { XCTAssertEqual(calendar.date(byAdding: .day, value: 1, to: a), b) }
    }
}
