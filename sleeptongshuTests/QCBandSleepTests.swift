import XCTest
@testable import sleeptongshu

final class QCBandSleepTests: XCTestCase {
    func testHK90VitalsUseSameDeviceKeyAndUploadOnlyRealSamples() throws {
        let device = UUID()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let date = now.addingTimeInterval(-60)
        let rows: [[String: Any]] = [
            ["kind": "heart", "date": date, "value": 63],
            ["kind": "heart", "date": date, "value": 63],
            ["kind": "oxygen", "date": date, "value": 98],
            ["kind": "hrv", "date": date, "value": 44],
            ["kind": "stress", "date": date, "value": 32],
            ["kind": "stress", "date": date.addingTimeInterval(-1), "value": true],
            ["kind": "oxygen", "date": date.addingTimeInterval(-2), "value": 0],
            ["kind": "heart", "date": now.addingTimeInterval(1), "value": 64],
            ["kind": "stress", "date": now.addingTimeInterval(-8 * 86400), "value": 31],
            ["kind": "respiration", "date": date, "value": 12]
        ]
        let decoded = QCBandSleep.decodeVitals(rows, deviceID: device, name: "HK90_4B04", now: now)
        XCTAssertEqual(decoded.count, 4)
        let request = try XCTUnwrap(DeviceSyncRequest.vitalDays(decoded).first)
        XCTAssertEqual(request.kind, "vitals")
        XCTAssertEqual(request.device_id, WearableVital.deviceKey(device.uuidString))
        XCTAssertEqual(Set(request.vitals.map(\.kind)), ["heart", "oxygen", "hrv", "stress"])
        XCTAssertEqual(request.vitals.first { $0.kind == "hrv" }?.unit, "毫秒")
        XCTAssertNil(request.sleep)
    }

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
