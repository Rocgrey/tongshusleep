import XCTest
@testable import sleeptongshu

final class QCBandSleepTests: XCTestCase {
    func testDistinguishesEmptyHistoryFromInvalidReturnedSegments() {
        let device = UUID()
        let invalid: [[String: Any]] = [["start": "", "end": "", "type": 2]]
        guard case .failure(.emptyHistory) = QCBandSleep.importResult([], deviceID: device, name: "HK90"),
              case .failure(.invalidHistory) = QCBandSleep.importResult([invalid], deviceID: device, name: "HK90") else {
            return XCTFail("Empty history and invalid segments must have separate statuses")
        }
    }

    func testPreservesStageTimingAndDoesNotInferSleepInGaps() throws {
        let rows: [[String: Any]] = [
            ["start": "2026-12-22 23:00:00", "end": "2026-12-23 01:00:00", "type": 3],
            ["start": "2026-12-23 01:30:00", "end": "2026-12-23 03:00:00", "type": 4],
            ["start": "2026-12-23 03:00:00", "end": "2026-12-23 04:00:00", "type": 5]
        ]
        let zone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let device = UUID()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let results = QCBandSleep.decode([rows, rows], deviceID: device, name: "HK90_4B04", timeZone: zone, now: now)
        let payload = try XCTUnwrap(results.first)
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(payload.segments.map(\.stage), [.deep, .unobserved, .rem, .unobserved])
        XCTAssertEqual(payload.segments[1].minutes, 30)
        XCTAssertEqual(payload.source, .band)
        XCTAssertNil(payload.averageHeartRate)
        XCTAssertNoThrow(try payload.validate())
        XCTAssertTrue(QCBandSleep.decode([rows + [rows[0]]], deviceID: device, name: "HK90", timeZone: zone, now: now).isEmpty)
        XCTAssertTrue(QCBandSleep.decode([[rows[2]]], deviceID: device, name: "HK90", timeZone: zone, now: now).isEmpty)
    }
}
