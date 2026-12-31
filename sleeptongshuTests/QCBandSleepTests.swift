import XCTest
@testable import sleeptongshu

final class QCBandSleepTests: XCTestCase {
    func testV2FillsMissingNightsAndSkipsOverlappingCopies() throws {
        let first = [["start": "2026-12-22 23:00:00", "end": "2026-12-23 05:00:00", "type": 3] as [String: Any]]
        let duplicate = [["start": "2026-12-22 23:01:00", "end": "2026-12-23 05:01:00", "type": 2] as [String: Any]]
        let second = [["start": "2026-12-23 23:00:00", "end": "2026-12-24 05:00:00", "type": 2] as [String: Any]]
        let nights = Array(repeating: first, count: 7) + [duplicate, second]
        let id = UUID()
        let records = QCBandSleep.decode(nights, deviceID: id, name: "HK50", now: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(records.count, 2)
        XCTAssertEqual(records.first?.segments.first?.stage, .deep)
        XCTAssertEqual(records.last?.segments.first?.stage, .light)
        XCTAssertEqual(Set(records.map(\.id)).count, 2)
        let other = QCBandSleep.decode(nights, deviceID: UUID(), name: "HK50", now: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertTrue(Set(records.map(\.id)).isDisjoint(with: other.map(\.id)))
    }

    func testHK50ModelAndRecordsAreSeparateFromHK90() throws {
        for name in ["HK50_4B04", "hk-50", "HK50-1234", "HK 50", "HK_50"] {
            XCTAssertEqual(QCBandSleep.model(name), "HK50")
        }
        XCTAssertFalse(DevicePresentation.family("HK500").isHKBand)
        XCTAssertEqual(QCBandSleep.vitalOrigin(for: "HK90_4B04"), "HK90 · 设备历史")
        let device = UUID()
        let key = WearableVital.deviceKey(device.uuidString)
        let now = Date.now
        let rows: [[String: Any]] = [["kind": "hrv", "date": now, "value": 45]]
        let hk50 = QCBandSleep.decodeVitals(rows, deviceID: device, name: "HK50_1234", now: now)
        let hk90 = QCBandSleep.decodeVitals(rows, deviceID: UUID(), name: "HK90", now: now)
        XCTAssertEqual(hk50.first?.origin, "HK50 · 设备历史")
        XCTAssertEqual(DeviceSyncRequest.vitalDays(hk50).first?.vitals.first?.unit, "毫秒")
        XCTAssertEqual(QCBandSleep.latestReadings(hk50 + hk90, device: key, now: now).map(\.device), [key])
        let night: [[String: Any]] = [["start": "2026-12-22 23:00:00", "end": "2026-12-23 05:00:00", "type": 3]]
        func record(_ id: UUID, _ model: String) throws -> SleepRecord {
            let payload = try XCTUnwrap(QCBandSleep.decode([night], deviceID: id, name: model,
                timeZone: .current, now: Date(timeIntervalSince1970: 1_800_000_000)).first)
            return SleepRecord(payload)
        }
        let first = try record(device, "HK50")
        let other = try record(UUID(), "HK90")
        let source = SleepDashboardSource.device
        XCTAssertEqual(source.records([other, first], connectedKB09: nil, connectedHKBand: key).map(\.id), [first.id])
        XCTAssertTrue(source.records([other], connectedKB09: nil, connectedHKBand: key).isEmpty)
    }

    func testScheduledPressureFillsGapsWithoutReplacingOrDuplicatingAbsoluteSamples() throws {
        let time = Date.now.addingTimeInterval(-60)
        let rows: [[String: Any]] = [
            ["kind": "stress", "date": time, "value": 42],
            ["kind": "timedStress", "date": time, "value": 43],
            ["kind": "timedStress", "date": time.addingTimeInterval(-1800), "value": 37],
            ["kind": "timedStress", "date": time.addingTimeInterval(-3600), "value": 38],
            ["kind": "timedStress", "date": time.addingTimeInterval(-5400), "value": 0],
            ["kind": "timedStress", "date": time.addingTimeInterval(-7200), "value": 101],
            ["kind": "timedStress", "date": time.addingTimeInterval(1800), "value": 39]
        ]
        for model in ["HK50", "HK90"] {
            let device = UUID()
            let points = QCBandSleep.decodeVitals(rows + rows, deviceID: device, name: model, now: time)
            XCTAssertEqual(points.map(\.value), [38, 37, 42])
            XCTAssertTrue(points.allSatisfy { $0.kind == .stress })
            XCTAssertEqual(points, QCBandSleep.decodeVitals(rows.reversed(), deviceID: device, name: model, now: time))
            XCTAssertEqual(DeviceSyncRequest.vitalDays(points).flatMap(\.vitals).count, 3)
            let onlyTimed = QCBandSleep.decodeVitals(Array(rows.dropFirst()), deviceID: device, name: model, now: time)
            XCTAssertEqual(onlyTimed.map(\.value), [38, 37, 43])
        }
    }

    func testHK90PressureBandsAndHRVExcludeMissingAndForeignReadings() {
        XCTAssertEqual([0, 1, 29, 30, 59, 60, 79, 80, 100, 101, 255].map { QCBandSleep.pressureBand(Double($0)) },
                       [nil, 0, 0, 1, 1, 2, 2, 3, 3, nil, nil])
        let device = UUID()
        let time = Date.now
        let points = QCBandSleep.decodeVitals([
            ["kind": "stress", "date": time, "value": 62],
            ["kind": "stress", "date": time.addingTimeInterval(-30), "value": 101],
            ["kind": "stress", "date": time.addingTimeInterval(-90), "value": 0],
            ["kind": "hrv", "date": time, "value": 45],
            ["kind": "hrv", "date": time.addingTimeInterval(-60), "value": 0]
        ], deviceID: device, name: "HK90", now: time)
        XCTAssertEqual(points.count, 2)
        let latest = QCBandSleep.latestReadings(points, device: WearableVital.deviceKey(device.uuidString), now: time)
        XCTAssertEqual(latest.map(\.kind), [.stress, .hrv])
        XCTAssertEqual(latest.last?.displayUnit, "毫秒")
        XCTAssertTrue(QCBandSleep.latestReadings(points, device: "other").isEmpty)
    }

    func testHK90StepsUseDailyTotalsWithoutAddingOrInventingMissingDays() throws {
        let id = UUID()
        let today = try XCTUnwrap(StepDates.date("2026-12-28"))
        let yesterday = today.addingTimeInterval(-86400)
        let now = today.addingTimeInterval(36000)
        let rows: [[String: Any]] = [
            ["stepDay": today, "total": 421],
            ["stepDay": today, "intervals": ["2026-12-28 09:00:00": 104]],
            ["stepDay": yesterday, "intervals": ["2026-12-27 08:00:00": 211, "2026-12-27 08:15:00": 600]],
            ["stepDay": today.addingTimeInterval(-2 * 86400), "total": 999],
            ["stepDay": today.addingTimeInterval(-3 * 86400), "intervals": ["2026-12-27 08:00:00": 200]],
            ["stepDay": today.addingTimeInterval(-4 * 86400), "intervals": ["2026-12-24 08:00:00": 0]],
            ["stepDay": today.addingTimeInterval(-5 * 86400), "intervals": ["2026-12-23 08:00:00": 200001]],
            ["stepDay": today.addingTimeInterval(-7 * 86400), "intervals": ["2026-12-21 08:00:00": 77]]
        ]
        let days = QCBandSleep.stepDays(rows, deviceID: id, name: "HK90_4B04", timeZone: StepDates.timeZone, now: now)
        XCTAssertEqual(days.map(\.steps), [0, 811, 421])
        XCTAssertEqual(DeviceStepDay.merge(days, into: days).count, 3)
        let request = DeviceSyncRequest.step(try XCTUnwrap(days.last))
        XCTAssertEqual(request.device_id, WearableVital.deviceKey(id.uuidString))
        XCTAssertEqual(request.steps?.steps, 421)
        XCTAssertEqual(request.record_date, "2026-12-28")
    }

    func testLatestHK90ReadingsOnlyUseValidSamplesFromConnectedBand() {
        let now = Date.now
        func point(_ device: String, _ kind: VitalKind, _ value: Double, _ offset: Double) -> WearableVital {
            WearableVital(device: device, deviceLabel: "HK90", date: now.addingTimeInterval(offset),
                          kind: kind, value: value, origin: QCBandSleep.vitalOrigin(for: "HK90"))
        }
        let points = [point("A", .heart, 65, -5), point("B", .heart, 72, -1), point("A", .heart, 57, -60),
                      point("A", .oxygen, 98, -8), point("A", .oxygen, 255, -1), point("A", .oxygen, 95, 120)]
        XCTAssertEqual(QCBandSleep.latestReadings(points, device: "A", now: now).map(\.value), [65, 98])
        XCTAssertEqual(QCBandSleep.latestReadings(points, device: "B", now: now).map(\.value), [72])
        XCTAssertTrue(QCBandSleep.latestReadings(points, device: nil, now: now).isEmpty)
    }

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

    func testNightSignalsExcludeOtherDevicesAwakeAndUnrecordedIntervals() throws {
        let device = UUID()
        let zone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let rows: [[String: Any]] = [
            ["start": "2026-12-22 23:00:00", "end": "2026-12-22 23:30:00", "type": 3],
            ["start": "2026-12-23 00:00:00", "end": "2026-12-23 00:30:00", "type": 1],
            ["start": "2026-12-23 00:30:00", "end": "2026-12-23 01:00:00", "type": 2]
        ]
        let payload = try XCTUnwrap(QCBandSleep.decode([rows], deviceID: device, name: "HK90", timeZone: zone,
                                                       now: Date(timeIntervalSince1970: 1_800_000_000)).first)
        let key = WearableVital.deviceKey(device.uuidString)
        func sample(_ kind: VitalKind, _ minute: Double, _ value: Double, device: String = key) -> WearableVital {
            WearableVital(device: device, deviceLabel: "test", date: payload.start.addingTimeInterval(minute * 60),
                          kind: kind, value: value, origin: QCBandSleep.vitalOrigin(for: "HK90"))
        }
        let records = [sample(.heart, 5, 60), sample(.heart, 95, 70), sample(.heart, 40, 180),
                       sample(.heart, 70, 180), sample(.heart, 5, 180, device: "other"),
                       sample(.oxygen, 120, 99), sample(.temperature, 100, 36.2)]
        let signals = try XCTUnwrap(QCBandSleep.nightSignals(record: SleepRecord(payload), samples: records))
        XCTAssertEqual(signals.series[.heart]?.mean, 65)
        XCTAssertEqual(signals.series[.temperature]?.mean, 36.2)
        XCTAssertNil(signals.series[.oxygen])
        XCTAssertEqual(try DeviceSyncRequest.sleep(SleepRecord(payload)).device_id, key)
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
