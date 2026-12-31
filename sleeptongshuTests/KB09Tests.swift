import XCTest
@testable import sleeptongshu

final class KB09Tests: XCTestCase {
    let device = UUID()
    let deviceName = "KB09_0410"
    let t = 1_800_000_000.0
    var now: Date { Date(timeIntervalSince1970: t + 3600) }

    func testKB06PreservesEachPulseAndDistinguishesRestingSamples() {
        var raw = KB09History()
        raw.readings = (0..<12).map { (t + Double($0) * 300, .heart, 68) }
        raw.restingHeart = [(t * 1000, 59), ((t+90)*1000, 62), (t+90, 62), (t+100, 0)]
        let batch = raw.decode(deviceID: device, name: "KB06", now: now)
        XCTAssertEqual(batch.vitals.count, 13)
        XCTAssertEqual(batch.vitals.filter(\.isRestingHeart).count, 1)
        XCTAssertEqual(batch.vitals.first?.value, 68)
        XCTAssertTrue(batch.summary.contains("静息心率 1 条"))
        XCTAssertTrue(batch.summary.contains("心率 12 条"))
        XCTAssertEqual(DeviceSyncRequest.vitalDays(batch.vitals).flatMap(\.vitals).count, 13)
        XCTAssertEqual(KBMonitor.latestSamples(batch.vitals, device: WearableVital.deviceKey(device.uuidString), now: now)[.heart],
                       Date(timeIntervalSince1970: t+3300))
    }

    func testKB06PollIsForegroundOnlyAndDefersWhileBusy() {
        var schedule = KB06PollSchedule()
        func delay(_ seconds: Double, active: Bool = true, ready: Bool = true, busy: Bool = false) -> Double? {
            schedule.delay(now: now.addingTimeInterval(seconds), active: active, ready: ready, busy: busy)
        }
        XCTAssertNil(delay(0))
        schedule.reset(from: now)
        XCTAssertEqual(delay(0), 300)
        XCTAssertEqual(delay(299), 1)
        XCTAssertNil(delay(310, active: false))
        XCTAssertNil(delay(310, ready: false))
        XCTAssertEqual(delay(310, busy: true), 10)
        XCTAssertEqual(delay(320), 0)
        schedule.reset(from: now.addingTimeInterval(320))
        XCTAssertEqual(delay(320), 300)
    }

    func testKB06MonitorTimesExcludeManualOtherDevicesAndInvalidSamples() {
        func sample(_ kind: VitalKind, _ seconds: Double, origin: String = "KB06 · 设备历史",
                    key: String = "watch", value: Double = 80) -> WearableVital {
            WearableVital(device: key, deviceLabel: "KB06", date: now.addingTimeInterval(seconds),
                          kind: kind, value: value, origin: origin)
        }
        let rows = [sample(.heart, -30), sample(.heart, -300), sample(.heart, -1, origin: "KB06 · 佩戴测量"),
                    sample(.oxygen, -10, origin: "KB06 · 佩戴测量"), sample(.oxygen, -1, key: "other"),
                    sample(.oxygen, 10), sample(.oxygen, -10, value: 255),
                    sample(.stress, -90), sample(.hrv, -120)]
        let latest = KBMonitor.latestSamples(rows, device: "watch", now: now)
        XCTAssertEqual(latest[.heart], now.addingTimeInterval(-30))
        XCTAssertNil(latest[.oxygen])
        XCTAssertEqual(latest[.stress], now.addingTimeInterval(-90))
        XCTAssertEqual(latest[.hrv], now.addingTimeInterval(-120))
        XCTAssertEqual(KBMonitor.latestSamples(rows + rows, device: "watch", now: now), latest)
        XCTAssertEqual(KBMonitor.latestSamples([sample(.oxygen, -5, origin: "KB06 · 实时回传（手机接收时间）")],
                                               device: "watch", now: now)[.oxygen], now.addingTimeInterval(-5))
    }

    func testKB06MonitoringUsesReturnedIntervalAndWaitsForNewSamples() {
        let heart = KBMonitor.Setting(enabled: true, minutes: 15)
        let oxygen = KBMonitor.Setting(enabled: true)
        let off = KBMonitor.Setting(enabled: false, minutes: 0)
        XCTAssertEqual(heart.intervalText, "每 15 分钟")
        XCTAssertEqual(oxygen.intervalText, "手环控制")
        XCTAssertEqual(off.intervalText, "已关闭")
        XCTAssertFalse(off.waiting(last: nil, since: nil, now: now))
        XCTAssertTrue(oxygen.waiting(last: nil, since: nil, now: now))
        XCTAssertTrue(oxygen.waiting(last: now.addingTimeInterval(-86400), since: nil, now: now))
        XCTAssertFalse(oxygen.waiting(last: now, since: nil, now: now))
        XCTAssertTrue(heart.waiting(last: now.addingTimeInterval(-60), since: now, now: now))
        XCTAssertFalse(heart.waiting(last: now.addingTimeInterval(-1799), since: nil, now: now))
        XCTAssertTrue(heart.waiting(last: now.addingTimeInterval(-1800), since: nil, now: now))
    }

    func testKB06HistoryEchoOfManualMeasurementIsNotAnAutoSample() {
        let manual = WearableVital(device: "kb", deviceLabel: "KB06", date: now.addingTimeInterval(-9.5),
                                   kind: .oxygen, value: 97, origin: "KB06 · 佩戴测量")
        var echo = manual
        echo.origin = "KB06 · 设备历史"
        echo.date = now.addingTimeInterval(-10)
        var independent = echo
        independent.kind = .heart
        let latest = KBMonitor.latestSamples([echo, independent, manual], device: "kb", now: now)
        XCTAssertNil(latest[.oxygen])
        XCTAssertEqual(latest[.heart], independent.date)
        XCTAssertEqual(KBMonitor.latestSamples([echo], device: "kb", now: now)[.oxygen], echo.date)
    }

    func testKB06ManualHeartAcceptsOnlyCurrentValidResults() {
        var measurement = KB06Measurement(kind: .heart, start: now.addingTimeInterval(-10))
        measurement.receive(value: 78, timestamp: t, now: now)
        measurement.receive(value: 66, timestamp: t+3601, now: now)
        measurement.receive(value: 255, timestamp: 0, now: now)
        XCTAssertNil(measurement.result)
        measurement.receive(value: 70, timestamp: (t+3599)*1000, now: now)
        measurement.receive(value: 60, timestamp: t+3595, now: now)
        XCTAssertEqual(measurement.result?.value, 70)
        measurement.receive(value: 72, timestamp: 0, now: now)
        XCTAssertEqual(measurement.result?.date, now)
        XCTAssertEqual(measurement.result?.value, 72)
    }

    func testKB06ManualOxygenRejectsInvalidAndMissingReadings() {
        var measurement = KB06Measurement(kind: .oxygen, start: now)
        for value in [Double.nan, 0, 1, 49, 101, 255] { measurement.receive(value: value, timestamp: 0, now: now) }
        XCTAssertNil(measurement.result)
        measurement.receive(value: 98, timestamp: now.timeIntervalSince1970, now: now)
        XCTAssertEqual(measurement.result?.value, 98)
    }

    func testKB06DedicatedHistoryWinsAndSupplementalFillsMissingTimes() {
        var raw = KB09History(readings: [(t, .heart, 65), (t * 1000, .oxygen, 98), (t+10, .oxygen, 0)])
        raw.addLegacy(milliseconds: Int(t), stress: 0, oxygen: 97)
        raw.addLegacy(milliseconds: Int(t+10)*1000, stress: 0, oxygen: 96)
        raw.supplemental += [(t * 1000, .heart, 66), (t+20, .heart, 72), ((t+20)*1000, .heart, 72)]
        let batch = raw.decode(deviceID: device, name: "KB06", now: now)
        XCTAssertEqual(batch.vitals.filter { $0.kind == .heart }.map(\.value), [65, 72])
        XCTAssertEqual(batch.vitals.filter { $0.kind == .oxygen }.map(\.value), [98, 96])
        let key = WearableVital.deviceKey(device.uuidString)
        XCTAssertEqual(QCBandSleep.latestReadings(batch.vitals, device: key, now: now).map(\.value), [72, 96])
        XCTAssertEqual(DeviceSyncRequest.vitalDays(batch.vitals).flatMap(\.vitals).count, 4)
    }

    func testKB06ConflictingStaleAndInvalidSamplesAreNotSubstituted() {
        var history = KB09History(readings: [(t, .heart, 65), (t, .heart, 77), (t+1, .oxygen, 97)])
        history.supplemental = [(t, .heart, 67), (t+3, .heart, 255), (t+4, .oxygen, 101),
                                (t+5, .oxygen, 94), (t+5, .oxygen, 92), (t+4000, .heart, 66)]
        history.addLegacy(milliseconds: Int(t-31*86400)*1000, stress: 0, oxygen: 95)
        let samples = history.decode(deviceID: device, name: "KB06", now: now).vitals
        XCTAssertEqual(samples.map(\.kind), [.oxygen])
        XCTAssertEqual(samples.first?.value, 97)
    }

    func testKB06HeartAndOxygenCoverOlderNightsWithoutChangingKB09OrSteps() {
        let earlier = t - 8 * 86400
        let history = KB09History(readings: [(earlier, .heart, 68), (earlier*1000, .oxygen, 96),
                                             (earlier, .stress, 35), (t-31*86400, .heart, 66)],
                                  activities: [(earlier, 20)])
        let result = history.decode(deviceID: device, name: "KB06", now: now)
        XCTAssertEqual(Set(result.vitals.map(\.kind)), [.heart, .oxygen])
        XCTAssertTrue(result.days.isEmpty)
        XCTAssertTrue(history.decode(deviceID: device, name: deviceName, now: now).vitals.isEmpty)
    }

    func testKB06IncludesDecember22To24ButRejectsOlderAndFutureNights() throws {
        let today = try XCTUnwrap(StepDates.date("2026-12-30"))
        let nights = try ["2026-11-30", "2026-12-22", "2026-12-23", "2026-12-24", "2026-12-31"].map { date in
            let end = try XCTUnwrap(StepDates.date(date)).timeIntervalSince1970 + 7 * 3600
            let start = (end - 8 * 3600) * 1000
            return KB09History.Night(start: start, end: end * 1000, points: [(start, 1)])
        }
        let raw = KB09History(nights: nights)
        let result = raw.decode(deviceID: device, name: "KB06", now: today)
        XCTAssertEqual(result.sleep.map { StepDates.format($0.end) }, ["2026-12-22", "2026-12-23", "2026-12-24"])
        XCTAssertEqual(raw.decode(deviceID: device, name: "KB09", now: today).sleep.count, 1)
    }

    func testKB06MixedTimestampsAreNormalizedBeforeFilteringAndDeduplication() throws {
        let ms = t * 1000
        let raw = KB09History(
            nights: [.init(start: ms, end: ms+3600000, points: [(ms,1), (ms+600000,0)]),
                     .init(start: t, end: t+3600, points: [(t,1), (t+600,0)])],
            readings: [(ms+60000,.heart,65), (t+60,.heart,65), (ms+4000000,.stress,35)],
            skinTemperatures: [(ms+120000,33.5)],
            activities: [(ms,25), (t,25), (ms+300000,10), (ms-86400000*8,50)])
        let result = raw.decode(deviceID: device, name: "KB06", now: now)
        XCTAssertEqual(result.days.map(\.steps), [35])
        XCTAssertEqual(result.sleep.count, 1)
        XCTAssertEqual(result.sleep.first?.segments.count, 2)
        XCTAssertEqual(result.vitals.map(\.kind), [.heart, .temperature])
        XCTAssertEqual(result.vitals.first?.date.timeIntervalSince1970, t+60)
    }

    func testKB06SignalsKeepDeviceAndSkinTemperatureIdentity() throws {
        XCTAssertEqual(DevicePresentation.family("KB06_0123"), .kb06)
        XCTAssertEqual(DevicePresentation.family("KB060"), .other)
        var history = KB09History(nights: [.init(start: t, end: t+3600, points: [(t,1)])])
        history.readings = [(t+60,.heart,60), (t+61,.oxygen,97), (t+62,.hrv,40), (t+64,.stress,30)]
        history.skinTemperatures = [(t+90,33.5), (t+90,33.5), (t+91,0), (t-86400*8,34)]
        history.activities = [(t,12), (t,12)]
        let batch = history.decode(deviceID: device, name: "KB06_0123", now: now)
        let other = history.decode(deviceID: UUID(), name: deviceName, now: now)
        let key = WearableVital.deviceKey(device.uuidString)
        let record = SleepRecord(try XCTUnwrap(batch.sleep.first))
        XCTAssertTrue(record.metadata?.externalID?.hasPrefix("kb06:" + key + ":") == true)
        XCTAssertEqual(try DeviceSyncRequest.sleep(record).device_id, key)
        XCTAssertEqual(batch.days.first?.steps, 12)
        XCTAssertEqual(DeviceSyncRequest.step(try XCTUnwrap(batch.days.first)).device_id, key)
        XCTAssertEqual(batch.vitals.count, 5)
        let samples = batch.vitals + other.vitals
        XCTAssertEqual(QCBandSleep.latestReadings(samples, device: key, now: now).count, 4)
        let signals = try XCTUnwrap(QCBandSleep.nightSignals(record: record, samples: samples))
        XCTAssertEqual(signals.series[.temperature]?.count, 1)
        XCTAssertEqual(signals.series[.heart]?.count, 1)
        let upload = try XCTUnwrap(DeviceSyncRequest.vitalDays(samples).first { $0.device_id == key })
        let skin = try XCTUnwrap(upload.vitals.first { $0.kind == "temperature" })
        XCTAssertEqual(upload.details.skin_temperature_ids, [skin.id])
        XCTAssertTrue(upload.device_name?.hasPrefix("KB06") == true)
        XCTAssertTrue(batch.summary.contains("皮肤温度"))
        history.skinTemperatures = []
        history.readings.append((t+90,.temperature,36.5))
        let body = history.decode(deviceID: device, name: "KB06", now: now)
        XCTAssertNil(DeviceSyncRequest.vitalDays(body.vitals).first?.details.skin_temperature_ids)
    }

    func testConnectedDeviceScopeExcludesDifferentWatchesAndLeavesExplicitSourcesAvailable() throws {
        let history = KB09History(nights: [.init(start: t, end: t+3600, points: [(t,1)])])
        let payload = try XCTUnwrap(history.decode(deviceID: device, name: deviceName, now: now).sleep.first)
        let key = WearableVital.deviceKey(device.uuidString)
        var other = try XCTUnwrap(history.decode(deviceID: UUID(), name: deviceName, now: now).sleep.first)
        let sameModel = SleepRecord(other)
        other.id = UUID()
        other.metadata?.externalID = "qcband:\(key):123"
        let hk90 = SleepRecord(other)
        other.id = UUID()
        other.source = .healthKit
        let health = SleepRecord(other)
        var records = [sameModel, hk90, health]
        XCTAssertTrue(SleepDashboardSource.device.records(records, connectedKB09: key).isEmpty)
        records.append(SleepRecord(payload))
        XCTAssertEqual(SleepDashboardSource.device.records(records, connectedKB09: key).map(\.id), [payload.id])
        XCTAssertEqual(SleepDashboardSource.device.records(records, connectedKB09: nil).count, 3)
        XCTAssertEqual(SleepDashboardSource.health.records(records, connectedKB09: key).map(\.id), [health.id])
        XCTAssertEqual(SleepDashboardSource.all.records(records, connectedKB09: key).count, 4)
    }

    func testEmptyResponseIsNotConfusedWithInvalidOrFailedRead() {
        var history = KB09History()
        func message() -> String { history.decode(deviceID: device, name: deviceName, now: now).summary }
        XCTAssertTrue(message().contains("未返回历史记录"))
        history.receivedSleepPoints = true
        XCTAssertTrue(message().contains("收到睡眠数据"))
        history = KB09History(issues: ["睡眠分期"])
        XCTAssertFalse(message().contains("未返回历史记录"))
        history.disabled = ["血氧"]
        history.clockMismatch = true
        XCTAssertTrue(message().contains("未完成：睡眠分期"))
        XCTAssertTrue(message().contains("自动监测已关闭：血氧"))
        XCTAssertTrue(message().contains("时间不一致"))
    }

    func testRecognizesVariantsButOnlyReconnectsToTheChosenDevice() {
        for value in ["KB09", "kb-09", "KB09_0410", " KB09 Pro"] {
            XCTAssertEqual(DevicePresentation.family(value), .kb09)
        }
        XCTAssertEqual(DevicePresentation.family("KB090"), .other)
        var policy = BIOAutoConnectionPolicy()
        XCTAssertFalse(policy.accepts(id: device, remembered: []))
        let saved = RememberedDevice(id: device, name: deviceName, lastConnected: now, verifiedConnection: true)
        XCTAssertTrue(policy.accepts(id: device, remembered: [saved]))
        XCTAssertFalse(policy.accepts(id: UUID(), remembered: [saved]))
        policy.excluded.insert(device)
        XCTAssertFalse(policy.accepts(id: device, remembered: [saved]))
    }

    func testNightTracksOnlyMatchingAsleepReadingsAndUsesStableUploadKey() throws {
        let night = KB09History.Night(start: t, end: t+3600,
            points: [(t,16), (t+60,0), (t+900,1), (t+1200,2), (t+1500,5), (t+1800,99), (t+3600,17)])
        var history = KB09History(nights: [night, night])
        history.readings = [(t+40,.heart,100), (t+80,.heart,60), (t+1300,.heart,150),
                            (t+1600,.heart,70), (t+2000,.heart,125), (t+1600,.respiration,15)]
        history.addLegacy(milliseconds: Int(t+90)*1000, stress: 0, oxygen: 98)
        history.addLegacy(milliseconds: Int(t+1300)*1000, stress: 30, oxygen: 0)
        let batch = history.decode(deviceID: device, name: deviceName, now: now)
        XCTAssertEqual(batch.sleep.count, 1)
        let payload = try XCTUnwrap(batch.sleep.first)
        XCTAssertEqual(payload.segments.map(\.stage), [.unobserved,.deep,.light,.awake,.rem,.unobserved])
        XCTAssertNoThrow(try payload.validate())
        let other = history.decode(deviceID: UUID(), name: deviceName, now: now)
        let record = SleepRecord(payload)
        let signals = try XCTUnwrap(QCBandSleep.nightSignals(record: record, samples: batch.vitals + other.vitals))
        XCTAssertEqual(signals.series[.heart]?.count, 2)
        XCTAssertEqual(signals.series[.heart]?.mean, 65)
        XCTAssertEqual(signals.series[.oxygen]?.mean, 98)
        XCTAssertEqual(signals.series[.respiration]?.mean, 15)
        XCTAssertNil(signals.series[.stress])
        XCTAssertEqual(batch.vitals.filter { $0.kind == .stress }.count, 1)
        let key = WearableVital.deviceKey(device.uuidString)
        XCTAssertEqual(try DeviceSyncRequest.sleep(record).device_id, key)
        XCTAssertEqual(DeviceSyncRequest.vitalDays(batch.vitals).first?.device_id, key)
        XCTAssertEqual(history.decode(deviceID: device, name: deviceName, now: now).sleep.first?.id, payload.id)
    }

    func testRejectsInvalidHistoryAndKeepsIndependentVitalsAndDailySteps() throws {
        var raw = KB09History()
        raw.nights = [.init(start: t, end: t+60, points: [(t,1),(t,2)]),
                      .init(start: t, end: t+4000, points: [(t,1)]),
                      .init(start: t, end: t+3600, points: [(t,16),(t+90,3)])]
        raw.readings = [(t,.temperature,0), (t,.oxygen,101), (t,.hrv,44), (t,.hrv,44),
                        (t,.stress,50), (t,.stress,40), (t+4000,.heart,60), (t-86400*8,.heart,60)]
        raw.activities = [(t,30),(t,30),(t+60,50),(t+4000,12)]
        let result = raw.decode(deviceID: device, name: deviceName, now: now)
        XCTAssertTrue(result.sleep.isEmpty)
        XCTAssertEqual(result.vitals.map(\.kind), [.hrv])
        let day = try XCTUnwrap(result.days.first)
        XCTAssertEqual(day.steps, 80)
        XCTAssertEqual(DeviceSyncRequest.step(day).device_id, result.vitals.first?.device)
        XCTAssertEqual(DeviceStepDay.merge(result.days, into: result.days).count, 1)
    }
}
