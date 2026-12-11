import XCTest
@testable import sleeptongshu

final class BIOAutoConnectionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func saved(_ id: UUID = UUID(), name: String = "BIO-7349", offset: TimeInterval = 0) -> RememberedDevice {
        RememberedDevice(id: id, name: name, lastConnected: now.addingTimeInterval(offset), verifiedConnection: true)
    }

    func testFirstDiscoveryMatchesOnlyTheRequestedBIOName() {
        let policy = BIOAutoConnectionPolicy()
        for name in ["BIO-7349", " bio-7349 \n", "BIO7349"] {
            XCTAssertTrue(policy.accepts(id: UUID(), name: name, remembered: [], now: now))
        }
        for name in ["BIO-73490", "BIO-7350", "BIO", "BIO-7349-other", "L03", "耳机", ""] {
            XCTAssertFalse(policy.accepts(id: UUID(), name: name, remembered: [], now: now))
        }
    }

    func testSavedIdentifierWinsOverAnotherSameNameAndSurvivesMissingAdvertisementName() {
        let device = saved()
        let policy = BIOAutoConnectionPolicy()
        XCTAssertTrue(policy.accepts(id: device.id, name: "", remembered: [device], now: now))
        XCTAssertFalse(policy.accepts(id: UUID(), name: "BIO-7349", remembered: [device], now: now))
    }

    func testMostRecentVerifiedBIOTakesPriorityWithoutSelectingOtherWearables() {
        let older = saved(offset: -100)
        let latest = saved(offset: -10)
        let ring = saved(name: "L03", offset: 100)
        let unverified = RememberedDevice(id: UUID(), name: "BIO-7349", lastConnected: now)
        let devices = [ring, unverified, older, latest]
        let policy = BIOAutoConnectionPolicy()
        XCTAssertEqual(policy.preferred(in: devices)?.id, latest.id)
        XCTAssertTrue(policy.accepts(id: latest.id, name: "BIO-7349", remembered: devices, now: now))
        XCTAssertFalse(policy.accepts(id: older.id, name: "BIO-7349", remembered: devices, now: now))
        XCTAssertNil(policy.preferred(in: [ring, unverified]))
    }

    func testManualDisconnectPausesEvenAfterCooldownAndExplicitSearchResumes() {
        let id = UUID()
        var policy = BIOAutoConnectionPolicy()
        policy.failed(id, now: now)
        policy.pause()
        XCTAssertFalse(policy.accepts(id: id, name: "BIO-7349", remembered: [], now: now.addingTimeInterval(3600)))
        policy.resume()
        XCTAssertTrue(policy.accepts(id: id, name: "BIO-7349", remembered: [], now: now))
    }

    func testRepeatedFailuresBackOffAndDuplicateAdvertisementsCannotBypassCooldown() {
        let device = saved()
        var policy = BIOAutoConnectionPolicy()
        var time = now
        for expected: TimeInterval in [5, 15, 60, 300, 300] {
            XCTAssertEqual(policy.failed(device.id, now: time), expected)
            for _ in 0..<5 {
                XCTAssertFalse(policy.accepts(id: device.id, name: device.name, remembered: [device], now: time))
            }
            XCTAssertFalse(policy.accepts(id: device.id, name: device.name, remembered: [device], now: time.addingTimeInterval(expected - 0.1)))
            time = time.addingTimeInterval(expected)
            XCTAssertTrue(policy.accepts(id: device.id, name: device.name, remembered: [device], now: time))
        }
    }

    func testSuccessfulConnectionResetsFailureBackoff() {
        let id = UUID()
        var policy = BIOAutoConnectionPolicy()
        policy.failed(id, now: now)
        policy.failed(id, now: now)
        policy.succeeded(id)
        XCTAssertTrue(policy.accepts(id: id, name: "BIO-7349", remembered: [], now: now))
        XCTAssertEqual(policy.failed(id, now: now), 5)
    }

    func testCachedReconnectFailureFallsBackToAdvertisementsUntilSuccess() {
        var policy = BIOAutoConnectionPolicy()
        let device = saved()
        XCTAssertTrue(policy.canRetrieve(device.id))
        policy.failed(device.id, now: now)
        XCTAssertFalse(policy.canRetrieve(device.id))
        XCTAssertTrue(policy.accepts(id: device.id, name: "", remembered: [device], now: now.addingTimeInterval(6)))
        XCTAssertFalse(policy.accepts(id: UUID(), name: "BIO-7349", remembered: [device], now: now.addingTimeInterval(6)))
        policy.succeeded(device.id)
        XCTAssertTrue(policy.canRetrieve(device.id))
    }

    func testForgottenBIOIsExcludedAcrossRelaunchUntilManuallySelected() throws {
        let suite = "BIOAutoConnectionTests-\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let storage = RememberedDeviceStorage(defaults: defaults)
        let device = saved()
        storage.save([device])
        storage.saveBIOAutoExclusions([device.id])
        var restored = BIOAutoConnectionPolicy(excluded: storage.loadBIOAutoExclusions())
        XCTAssertNil(restored.preferred(in: storage.load()))
        XCTAssertFalse(restored.accepts(id: device.id, name: device.name, remembered: [], now: now))
        restored.resume()
        XCTAssertFalse(restored.accepts(id: device.id, name: device.name, remembered: [], now: now))
        restored.excluded.remove(device.id)
        storage.saveBIOAutoExclusions(restored.excluded)
        XCTAssertTrue(storage.loadBIOAutoExclusions().isEmpty)
        XCTAssertTrue(restored.accepts(id: device.id, name: device.name, remembered: [], now: now))
    }

    func testExistingSavedWearableRecordsNeedNoMigration() throws {
        let suite = "BIOAutoConnectionTests-\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let storage = RememberedDeviceStorage(defaults: defaults)
        let device = saved()
        storage.save([device])
        XCTAssertEqual(storage.load(), [device])
        XCTAssertTrue(storage.loadBIOAutoExclusions().isEmpty)
        XCTAssertEqual(BIOAutoConnectionPolicy().preferred(in: storage.load())?.id, device.id)
    }
}
