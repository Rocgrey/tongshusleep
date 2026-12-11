import XCTest
import SwiftProtobuf
@testable import sleeptongshu

final class BIATests: XCTestCase {
    private func datedOutput() throws -> IW_BIAOutput {
        var current = BIAWireOutput()
        var stamp = IW_DateTime(); stamp.dateTime.seconds = 1_700_000_000 + 8 * 3600; stamp.timeZone = 80
        current.time = stamp
        current.fields = [2: 21, 3: 14, 4: 42, 5: 55, 6: 35, 7: 5, 8: 2, 9: 10,
                          10: 1400, 11: 5, 12: 500, 13: 20, 14: 15, 15: 48, 16: 30,
                          17: 28, 18: 20, 19: 1, 20: 22, 21: 10, 22: 3, 23: 60]
        return try IW_BIAOutput(serializedBytes: current.serializedData(), partial: true)
    }
    func testJuneSDKTimestampShiftsEveryFloatWithoutLosingBodyFat() throws {
        let legacy = try datedOutput()
        XCTAssertFalse(legacy.hasBodyFatPercentage) // Same signature as the actual protocol mismatch.
        let report = try XCTUnwrap(BIAReport.decode(record(legacy), deviceKey: "synthetic", name: "BIO-7349", firmware: "103.0"))
        XCTAssertEqual(report.availableCount, 22)
        let expected: [Double] = [21, 14, 42, 55, 35, 5, 2, 10, 1400, 5, 500, 20, 15, 48, 30, 28, 20, 1, 22, 10, 3, 60]
        for (metric, value) in zip(BIAWireOutput.metrics, expected) { XCTAssertEqual(report[metric], value, metric.title) }
        XCTAssertEqual(report.measuredAt, Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(report.decodingVersion, 2)
        let roundTrip = try IW_HisData(serializedBytes: XCTUnwrap(Data(base64Encoded: report.payloadBase64)), partial: true)
        XCTAssertEqual(try roundTrip.thirdPartyDataV2.biaoutputData.serializedData(partial: true), try legacy.serializedData(partial: true))
    }
    func testDatedPartialOutputKeepsAbsentAndInvalidValuesMissing() throws {
        var current = BIAWireOutput(); current.time = IW_DateTime()
        current.fields = [2: 0, 3: .nan, 4: 40, 5: 101]
        let decoded = try BIAWireOutput.decode(IW_BIAOutput(serializedBytes: current.serializedData(), partial: true))
        XCTAssertEqual(decoded.values[BIAMetric.bodyFatPercentage.rawValue], 0)
        XCTAssertEqual(decoded.values[BIAMetric.muscleMassKg.rawValue], 40)
        XCTAssertNil(decoded.values[BIAMetric.bodyFatKg.rawValue])
        XCTAssertNil(decoded.values[BIAMetric.bodyWaterPercentage.rawValue])
        XCTAssertNil(decoded.values[BIAMetric.bmi.rawValue])
    }
    @MainActor func testOldShiftedReportsRepairFromRawPayloadAndKeepOriginalBackup() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let legacy = try datedOutput()
        var wrong = try decode(legacy)
        wrong.values = Dictionary(uniqueKeysWithValues: BIAMetric.allCases.compactMap { metric in metric.value(in: legacy).map { (metric.rawValue, $0) } })
        wrong.decodingVersion = nil; wrong.measuredAt = nil
        wrong.readingProfile = BIAProfile(heightCM: 170, weightKG: 65, sex: .male, age: 35)
        let original = try JSONEncoder().encode([wrong])
        let url = directory.appendingPathComponent(BIAStore.fileName(scope: "test|1"))
        try original.write(to: url)
        let store = BIAStore(directory: directory); store.load(scope: "test|1")
        for _ in 0..<100 where store.isLoadingProfile { try await Task.sleep(for: .milliseconds(10)) }
        let fixed = try XCTUnwrap(store.reports.first)
        XCTAssertEqual(fixed.id, wrong.id); XCTAssertEqual(fixed.readAt, wrong.readAt)
        XCTAssertEqual(fixed.readingProfile, wrong.readingProfile)
        XCTAssertEqual(fixed[.bodyFatPercentage], 21); XCTAssertEqual(fixed[.bmi], 22)
        XCTAssertEqual(fixed.availableCount, 22)
        XCTAssertEqual(try Data(contentsOf: url.appendingPathExtension("before-protocol-v2")), original)
        XCTAssertEqual(try JSONDecoder().decode([BIAReport].self, from: Data(contentsOf: url)).first, fixed)
        XCTAssertEqual(try fixed.correctingProtocolFields(), fixed)
    }
    private func record(_ output: IW_BIAOutput, sequence: UInt32 = 4, at: Date = Date(timeIntervalSince1970: 1_700_000_000)) throws -> WearableProbeRecord {
        var data = IW_HisData(); data.seq = sequence; data.thirdPartyDataV2.biaoutputData = output
        return try WearableProbeProtocol.record(data, type: 15, receivedAt: at)
    }
    private func decode(_ output: IW_BIAOutput, sequence: UInt32 = 4, device: String = "test-device", at: Date = Date(timeIntervalSince1970: 1_700_000_000)) throws -> BIAReport {
        try XCTUnwrap(BIAReport.decode(record(output, sequence: sequence, at: at), deviceKey: device, name: "BIO synthetic", firmware: "103"))
    }
    func testAllVendorFieldsKeepPresenceAndDocumentedUnits() throws {
        var output = IW_BIAOutput()
        output.bodyFatPercentage = 21; output.bodyFatKg = 14; output.muscleMassKg = 42
        output.bodyWaterPercentage = 55; output.bodyWaterKg = 35; output.visceralFatLevel = 5
        output.boneMassKg = 2; output.proteinKg = 10; output.bmrKcal = 1400; output.phaseAngleDeg = 5
        output.impedanceOhm = 500; output.icwKg = 20; output.ecwKg = 15; output.fatFreeMassKg = 48
        output.bodyCellMassKg = 30; output.intracellularMassKg = 28; output.extracellularMassKg = 20
        output.naKRatio = 1; output.bmi = 22; output.bodyCellMassIndex = 10; output.proteinFactor = 1
        output.idealWeightKg = 60 // Test protocol preservation only; never a user target.
        let report = try decode(output)
        XCTAssertEqual(report.availableCount, 22)
        XCTAssertTrue(BIAMetric.allCases.allSatisfy { report[$0] != nil })
        XCTAssertEqual(BIAMetric.muscleMassKg.unit, "kg")
        XCTAssertEqual(BIAMetric.fatFreeMassKg.unit, "kg")
        XCTAssertEqual(BIAMetric.bodyWaterPercentage.unit, "%")
        XCTAssertEqual(report[.muscleMassKg], 42)
        let restored = try IW_HisData(serializedBytes: XCTUnwrap(Data(base64Encoded: report.payloadBase64)))
        XCTAssertEqual(restored.thirdPartyDataV2.biaoutputData, output)
        XCTAssertNil(report.measuredAt)
    }
    func testAbsentIsNotZeroAndNonfiniteOrMalformedValuesAreNotReported() throws {
        var output = IW_BIAOutput(); output.bodyFatPercentage = 0
        output.muscleMassKg = .nan; output.bmrKcal = .infinity; output.bodyWaterPercentage = 101
        output.boneMassKg = -1
        let report = try decode(output)
        XCTAssertEqual(report[.bodyFatPercentage], 0)
        XCTAssertEqual(report.availableCount, 1)
        XCTAssertNil(report[.muscleMassKg]); XCTAssertNil(report[.bmrKcal])
        XCTAssertNil(report[.bodyWaterPercentage]); XCTAssertNil(report[.boneMassKg]); XCTAssertNil(report[.idealWeightKg])
        XCTAssertNil(try BIAReport.decode(record(IW_BIAOutput()), deviceKey: "d", name: "BIO", firmware: nil))
        XCTAssertNoThrow(try JSONEncoder().encode(report))
    }
    func testUnknownOrNonBIAHistoryAndMismatchedSequencesCannotCreateReports() throws {
        var data = IW_HisData(); data.seq = 1
        let health = try WearableProbeProtocol.record(data, type: 0)
        XCTAssertNil(try BIAReport.decode(health, deviceKey: "d", name: "BIO", firmware: nil))
        var output = IW_BIAOutput(); output.impedanceOhm = 500
        var bia = try record(output); bia.sequence += 1
        XCTAssertNil(try BIAReport.decode(bia, deviceKey: "d", name: "BIO", firmware: nil))
        bia.protobufBase64 = Data([255]).base64EncodedString()
        XCTAssertThrowsError(try BIAReport.decode(bia, deviceKey: "d", name: "BIO", firmware: nil))
    }
    func testRepeatedReadsPreserveFirstReadAndCorrectionsAndDevicesStayDistinct() throws {
        var output = IW_BIAOutput(); output.impedanceOhm = 500
        let first = try decode(output)
        let again = try decode(output, at: first.readAt.addingTimeInterval(86400))
        let merged = BIAReport.merge([again], into: [first])
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].readAt, first.readAt)
        XCTAssertEqual(merged[0].lastReadAt, again.readAt)
        XCTAssertNil(merged[0].measuredAt)
        let other = try decode(output, device: "second-device")
        output.impedanceOhm = 501
        let corrected = try decode(output)
        XCTAssertEqual(BIAReport.merge([corrected, other], into: merged).count, 3)
    }
    func testOldJSONOnlyProbeRecordsStillDecode() throws {
        var output = IW_BIAOutput(); output.phaseAngleDeg = 5.6
        var row = try record(output); row.protobufBase64 = nil
        XCTAssertNotNil(try BIAReport.decode(row, deviceKey: "d", name: "BIO", firmware: nil))
    }
    func testRealtimeFlagsCannotGenerateOrSubstituteBodyComposition() {
        var state = BIAAcquisition()
        state.receive(type: 1024, words: [])
        XCTAssertNil(state.contact)
        state.receive(type: 1024, words: [1]); XCTAssertEqual(state.contact, true)
        state.receive(type: 1024, words: [2]); XCTAssertEqual(state.contact, true)
        state.receive(type: 1024, words: [0]); XCTAssertEqual(state.contact, false)
        state.receive(type: 16, words: [1]); XCTAssertEqual(state.packets, 0)
        state.receive(type: 512, words: []); XCTAssertEqual(state.packets, 0)
        state.receive(type: 512, words: [500, 0]); XCTAssertFalse(state.resultAvailable)
        state.receive(type: 512, words: [500, 1]); XCTAssertTrue(state.resultAvailable)
        state.receive(type: 512, words: [500, 0]); XCTAssertTrue(state.resultAvailable)
        XCTAssertEqual(state.packets, 3)
    }
    func testBIACommandsUse5121024AndHistory15NotSDKEvent72() throws {
        for type: UInt32 in [512, 1024] {
            for stop in [false, true] {
                let command = try WearableProbeProtocol.sensorRequest(stop: stop, type: type)
                let sensor = try IW_RtSubscriber(serializedBytes: command.payload).sensor
                XCTAssertEqual(command.opcode, 0x70)
                XCTAssertEqual(sensor.type, type)
                XCTAssertEqual(sensor.operation, stop ? .sensorStopSync : .sensorStartSync)
            }
        }
        let query = try IW_HisSubscriber(serializedBytes: WearableProbeProtocol.historyRequest(type: 15).payload)
        XCTAssertEqual(query.itSync.type.rawValue, 15)
        XCTAssertEqual(WearableProbeReport(deviceName: "BIO", deviceKey: "d").channels.filter { $0.type == 15 }.count, 1)
    }
    @MainActor func testReportsAreScopedByStableAccountAndServerAndLogoutClearsThePage() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = BIAStore(directory: directory)
        var output = IW_BIAOutput(); output.impedanceOhm = 500
        let row = try decode(output)
        store.load(scope: "serverA|1")
        await store.merge([row], scope: "serverA|1")
        await store.merge([row], scope: "serverA|1")
        XCTAssertEqual(store.reports.count, 1)
        store.load(scope: "serverA|2")
        XCTAssertTrue(store.reports.isEmpty)
        await store.merge([row], scope: "serverA|1") // Late old-device callback.
        XCTAssertTrue(store.reports.isEmpty)
        XCTAssertNotEqual(BIAStore.fileName(scope: "serverA|1"), BIAStore.fileName(scope: "serverB|1"))
        store.load(scope: nil); XCTAssertTrue(store.reports.isEmpty)
        store.load(scope: "serverA|1")
        await store.merge([row], scope: "serverA|1")
        XCTAssertEqual(store.reports.first?.id, row.id)
        await store.delete(row.id); XCTAssertTrue(store.reports.isEmpty)
    }
    @MainActor func testDisconnectedClientNeverStartsOrClaimsSuccess() {
        let client = WearableProbeClient()
        XCTAssertFalse(client.canMeasureBIA)
        client.startBIA()
        XCTAssertFalse(client.biaState.isActive)
        XCTAssertFalse(client.isBusy)
        client.cancelBIA()
        XCTAssertNotEqual(client.biaState, .completed)
    }
    func testProfileValidationAndLocalBMIDoesNotReplaceDeviceBMI() throws {
        XCTAssertNil(BIAProfile(heightCM: 0, weightKG: 60, sex: .female, age: 30))
        XCTAssertNil(BIAProfile(heightCM: 170, weightKG: .nan, sex: .male, age: 30))
        XCTAssertNil(BIAProfile(heightCM: 170, weightKG: 60, sex: .unspecified, age: 30))
        XCTAssertNil(BIAProfile(heightCM: 170, weightKG: 60, sex: .male, age: 0))
        let profile = try XCTUnwrap(BIAProfile(heightCM: 180, weightKG: 81, sex: .male, age: 30))
        XCTAssertEqual(profile.bmi, 25, accuracy: 0.0001)
        var output = IW_BIAOutput(); output.bmi = 24; output.bodyFatPercentage = 20
        var row = try decode(output); row.readingProfile = profile
        XCTAssertEqual(row[.bmi], 24); XCTAssertEqual(row[.bodyFatPercentage], 20)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(row)) as? [String: Any])
        json.removeValue(forKey: "readingProfile")
        XCTAssertNil(try JSONDecoder().decode(BIAReport.self, from: JSONSerialization.data(withJSONObject: json)).readingProfile)
        var invalid = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(profile)) as? [String: Any])
        invalid["heightCM"] = 0
        XCTAssertThrowsError(try JSONDecoder().decode(BIAProfile.self, from: JSONSerialization.data(withJSONObject: invalid)))
    }
    @MainActor func testProfileIsAccountScopedPersistentAndReportSnapshotCannotBeRewritten() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = BIAStore(directory: directory)
        func load(_ scope: String) async throws {
            store.load(scope: scope)
            for _ in 0..<100 where store.isLoadingProfile { try await Task.sleep(for: .milliseconds(10)) }
            XCTAssertFalse(store.isLoadingProfile)
        }
        let a = try XCTUnwrap(BIAProfile(heightCM: 170, weightKG: 60, sex: .female, age: 30))
        let b = try XCTUnwrap(BIAProfile(heightCM: 180, weightKG: 81, sex: .male, age: 40))
        try await load("server|1")
        var output = IW_BIAOutput(); output.bmi = 24
        let old = try decode(output, sequence: 1)
        await store.merge([old], scope: "server|1")
        let savedA = await store.saveProfile(a, scope: "server|1"); XCTAssertTrue(savedA)
        let new = try decode(output, sequence: 2)
        await store.merge([new], scope: "server|1")
        XCTAssertEqual(store.reports.first { $0.sequence == 2 }?.readingProfile, a)
        let savedB = await store.saveProfile(b, scope: "server|1"); XCTAssertTrue(savedB)
        await store.merge([old, new], scope: "server|1")
        XCTAssertNil(store.reports.first { $0.sequence == 1 }?.readingProfile)
        XCTAssertEqual(store.reports.first { $0.sequence == 2 }?.readingProfile, a)
        try await load("server|2")
        XCTAssertNil(store.profile); XCTAssertTrue(store.reports.isEmpty)
        let stale = await store.saveProfile(a, scope: "server|1"); XCTAssertFalse(stale)
        XCTAssertNil(store.profile)
        store.load(scope: nil); XCTAssertNil(store.profile)
        try await load("server|1")
        XCTAssertEqual(store.profile, b)
        XCTAssertEqual(store.reports.first { $0.sequence == 2 }?.readingProfile, a)
    }
}
