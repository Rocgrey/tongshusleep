import XCTest
@testable import sleeptongshu

@MainActor final class SleepPlanTests: XCTestCase {
    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    private func directory() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("SleepPlanTests-" + UUID().uuidString) }

    func testSameDayIsIdempotentAndLedgerRestoresWithAccountAndServiceIsolation() throws {
        let directory = directory(); defer { try? FileManager.default.removeItem(at: directory) }
        let first = date("2026-12-01T10:00:00Z"), store = SleepPlanStore(directory: directory)
        store.load(service: "one", userID: 1, at: first)
        XCTAssertTrue(store.isReady); XCTAssertNil(store.ledger)
        XCTAssertEqual(try store.checkIn(at: first, timeZone: .gmt), .checkedIn(restarted: false))
        XCTAssertEqual(try store.checkIn(at: first.addingTimeInterval(60)), .alreadyCheckedIn)
        XCTAssertEqual(store.progress?.stars, 10)
        let id = store.ledger?.id
        store.load(service: "one", userID: 2); XCTAssertNil(store.ledger)
        store.load(service: "two", userID: 1); XCTAssertNil(store.ledger)
        store.load(service: "one", userID: 1, at: first)
        XCTAssertEqual(store.ledger?.id, id); XCTAssertEqual(store.progress?.days, 1)
        let restored = SleepPlanStore(directory: directory)
        restored.load(service: "one", userID: 1, at: first)
        XCTAssertEqual(restored.ledger, store.ledger)
        store.load(service: "one", userID: nil)
        XCTAssertFalse(store.isReady); XCTAssertNil(store.progress)
        XCTAssertThrowsError(try store.checkIn(at: first))
    }
    func testMissingDayRestartsStreakButRetainsStarsAndEarnedMilestones() throws {
        let directory = directory(); defer { try? FileManager.default.removeItem(at: directory) }
        let start = date("2026-12-01T10:00:00Z"), store = SleepPlanStore(directory: directory)
        store.load(service: "one", userID: 1)
        for offset in 0..<7 { try store.checkIn(at: start.addingTimeInterval(Double(offset) * 86400), timeZone: .gmt) }
        XCTAssertEqual(store.progress?.days, 7)
        store.refresh(at: start.addingTimeInterval(9 * 86400))
        XCTAssertEqual(store.progress?.days, 0); XCTAssertEqual(store.progress?.stars, 70)
        XCTAssertEqual(store.progress?.earnedMilestones, [7]); XCTAssertTrue(store.progress?.needsRestart == true)
        XCTAssertEqual(try store.checkIn(at: start.addingTimeInterval(9 * 86400)), .checkedIn(restarted: true))
        XCTAssertEqual(store.progress?.days, 1); XCTAssertEqual(store.progress?.stars, 80)
        XCTAssertNil(store.completionNote)
    }
    func testCompletionRequiresTwentyOneConsecutiveDaysAndDoesNotAwardAgain() throws {
        let directory = directory(); defer { try? FileManager.default.removeItem(at: directory) }
        let start = date("2026-12-01T10:00:00Z"), store = SleepPlanStore(directory: directory)
        store.load(service: "one", userID: 1)
        for offset in 0..<20 { try store.checkIn(at: start.addingTimeInterval(Double(offset) * 86400), timeZone: .gmt) }
        XCTAssertNil(store.completionNote); XCTAssertFalse(store.progress?.isComplete == true)
        try store.checkIn(at: start.addingTimeInterval(20 * 86400))
        XCTAssertTrue(store.progress?.isComplete == true); XCTAssertEqual(store.progress?.days, 21)
        XCTAssertEqual(store.progress?.earnedMilestones, [7,14,21])
        XCTAssertEqual(store.progress?.stars, 210)
        XCTAssertTrue(try XCTUnwrap(store.completionNote).contains("2026-12-21"))
        XCTAssertEqual(try store.checkIn(at: start.addingTimeInterval(60 * 86400)), .completed)
        XCTAssertEqual(store.progress?.days, 21); XCTAssertEqual(store.progress?.stars, 210)
        store.load(service: "one", userID: 1, at: start.addingTimeInterval(90 * 86400))
        XCTAssertTrue(store.progress?.isComplete == true)
        XCTAssertEqual(SleepPlanStore.contactURL.absoluteString, "https://sleep.tongshugene.net/#contact")
    }
    func testLongGapNeverCompletesThroughLifetimeCount() throws {
        let directory = directory(); defer { try? FileManager.default.removeItem(at: directory) }
        let start = date("2026-01-01T10:00:00Z"), store = SleepPlanStore(directory: directory)
        store.load(service: "one", userID: 1)
        for offset in 0..<25 { try store.checkIn(at: start.addingTimeInterval(Double(offset) * 2 * 86400), timeZone: .gmt) }
        XCTAssertEqual(store.progress?.stars, 250); XCTAssertEqual(store.progress?.days, 1)
        XCTAssertNil(store.completionNote)
    }
    func testMidnightDSTAndTravelUsePlanTimeZoneAndCalendarDays() throws {
        let directory = directory(); defer { try? FileManager.default.removeItem(at: directory) }
        let zone = TimeZone(identifier: "America/Los_Angeles")!, store = SleepPlanStore(directory: directory)
        store.load(service: "one", userID: 1)
        // DST spring jump: local March 7 / 8 / 9, with a 23-hour day.
        for timestamp in ["2026-03-07T20:00:00Z", "2026-03-08T19:00:00Z", "2026-03-09T19:00:00Z"] {
            try store.checkIn(at: date(timestamp), timeZone: zone)
        }
        XCTAssertEqual(store.progress?.days, 3)
        XCTAssertEqual(try store.checkIn(at: date("2026-03-10T06:59:00Z"), timeZone: TimeZone(identifier: "Asia/Shanghai")!), .alreadyCheckedIn)
        try store.checkIn(at: date("2026-03-10T07:00:00Z"), timeZone: .gmt)
        XCTAssertEqual(store.progress?.days, 4); XCTAssertEqual(store.ledger?.timeZoneID, zone.identifier)
        var autumn = SleepPlanLedger(timeZone: zone)
        let before = date("2026-11-01T08:30:00Z"), after = date("2026-11-01T09:30:00Z")
        autumn.checkIns = [.init(date: before, day: autumn.dayKey(before))]
        XCTAssertTrue(SleepPlanProgress(ledger: autumn, now: after).checkedToday)
        XCTAssertEqual(autumn.dayDistance(date("2026-10-31T19:00:00Z"), date("2026-11-01T20:00:00Z")), 1)
    }
    func testClockRollbackCannotCreateBackdatedCheckIn() throws {
        let directory = directory(); defer { try? FileManager.default.removeItem(at: directory) }
        let first = date("2026-12-02T10:00:00Z"), store = SleepPlanStore(directory: directory)
        store.load(service: "one", userID: 1)
        try store.checkIn(at: first, timeZone: .gmt)
        XCTAssertThrowsError(try store.checkIn(at: first.addingTimeInterval(-86400)))
        XCTAssertEqual(store.ledger?.checkIns.count, 1)
        XCTAssertTrue(store.progress?.clockMovedBack == true)
    }
    func testCorruptFileIsPreservedAndNoReplacementOrStarsAreWritten() throws {
        let directory = directory(); defer { try? FileManager.default.removeItem(at: directory) }
        let store = SleepPlanStore(directory: directory)
        store.load(service: "one", userID: 1)
        try store.checkIn()
        let file = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).first)
        let corrupt = Data("invalid ledger".utf8); try corrupt.write(to: file)
        store.load(service: "one", userID: 1)
        XCTAssertFalse(store.isReady); XCTAssertNotNil(store.message); XCTAssertNil(store.ledger)
        XCTAssertThrowsError(try store.checkIn())
        XCTAssertEqual(try Data(contentsOf: file), corrupt)
        store.load(service: "one", userID: 2); XCTAssertNil(store.message); XCTAssertTrue(store.isReady)
    }
    func testFailedWriteDoesNotPublishCheckInOrStars() throws {
        let directory = directory(); defer { try? FileManager.default.removeItem(at: directory) }
        try Data("not a directory".utf8).write(to: directory)
        let store = SleepPlanStore(directory: directory)
        store.load(service: "one", userID: 1)
        XCTAssertThrowsError(try store.checkIn())
        XCTAssertNil(store.ledger); XCTAssertNil(store.progress)
    }
    func testValidationRejectsDuplicateDaysBadZoneAndMismatchedDate() throws {
        let day = date("2026-12-01T10:00:00Z")
        var ledger = SleepPlanLedger(timeZone: .gmt)
        ledger.checkIns = [.init(date: day, day: "2026-12-01"), .init(date: day, day: "2026-12-01")]
        XCTAssertThrowsError(try ledger.validate())
        ledger.checkIns = [.init(date: day, day: "2026-12-02")]
        XCTAssertThrowsError(try ledger.validate())
        let invalid = Data("{\"version\":1,\"id\":\"\(UUID().uuidString)\",\"timeZoneID\":\"not-a-zone\",\"checkIns\":[]}".utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(SleepPlanLedger.self, from: invalid).validate())
    }
}
