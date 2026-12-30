import XCTest
@testable import sleeptongshu

final class BIOAutoConnectionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func saved(_ id: UUID = UUID(), name: String = "BIO-7349", offset: TimeInterval = 0) -> RememberedDevice {
        RememberedDevice(id: id, name: name, lastConnected: now.addingTimeInterval(offset), verifiedConnection: true)
    }

    func testFirstDiscoveryHasNoDefaultDevice() {
        let policy = BIOAutoConnectionPolicy()
        for name in ["BIO-7349", "KB06", "KB09", "HK50", "HK90"] {
            let unverified = RememberedDevice(id: UUID(), name: name, lastConnected: now)
            XCTAssertFalse(policy.accepts(id: unverified.id, remembered: [], now: now))
            XCTAssertFalse(policy.accepts(id: unverified.id, remembered: [unverified], now: now))
        }
    }

    func testSavedIdentifierWinsOverAnotherSameNameAndSurvivesMissingAdvertisementName() {
        let device = saved()
        let policy = BIOAutoConnectionPolicy()
        XCTAssertTrue(policy.accepts(id: device.id, remembered: [device], now: now))
        XCTAssertFalse(policy.accepts(id: UUID(), remembered: [device], now: now))
    }

    func testMostRecentVerifiedBIOTakesPriorityWithoutSelectingOtherWearables() {
        let older = saved(offset: -100)
        let latest = saved(offset: -10)
        let ring = saved(name: "L03", offset: 100)
        let unverified = RememberedDevice(id: UUID(), name: "BIO-7349", lastConnected: now)
        let devices = [ring, unverified, older, latest]
        let policy = BIOAutoConnectionPolicy()
        XCTAssertEqual(policy.preferred(in: devices)?.id, latest.id)
        XCTAssertTrue(policy.accepts(id: latest.id, remembered: devices, now: now))
        XCTAssertFalse(policy.accepts(id: older.id, remembered: devices, now: now))
        XCTAssertNil(policy.preferred(in: [ring, unverified]))
    }

    func testLastConnectedBandWinsRegardlessOfFamilyOrAdvertisementOrder() {
        let names = ["KB06", "KB09", "BIO-7349", "HK50_1234", "HK90_4B04", "E910"]
        let policy = BIOAutoConnectionPolicy()
        for name in names {
            let target = saved(name: name)
            let others = names.map { saved(name: $0, offset: -100) } +
                [saved(name: "L6", offset: 10), saved(name: "L03", offset: 20),
                 RememberedDevice(id: UUID(), name: "HK90", lastConnected: now.addingTimeInterval(30))]
            let history = others + [target]
            XCTAssertEqual(policy.preferred(in: history)?.id, target.id)
            for other in others {
                XCTAssertFalse(policy.accepts(id: other.id, remembered: history))
            }
            XCTAssertTrue(policy.accepts(id: target.id, remembered: history))
        }
    }

    func testSavedHK50SurvivesRelaunchAndDoesNotFallBackToKB09OnTimeout() throws {
        let suite = "LastBandTests-\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let storage = RememberedDeviceStorage(defaults: defaults)
        let prior = saved(name: "KB09", offset: -20)
        let latest = saved(name: "HK50_1234")
        storage.save([prior, latest])
        let devices = storage.load()
        var policy = BIOAutoConnectionPolicy()
        XCTAssertEqual(policy.preferred(in: devices)?.id, latest.id)
        policy.failed(latest.id, now: now)
        XCTAssertFalse(policy.accepts(id: prior.id, remembered: devices, now: now))
        XCTAssertFalse(policy.accepts(id: latest.id, remembered: devices, now: now))
        XCTAssertTrue(policy.accepts(id: latest.id, remembered: devices, now: now.addingTimeInterval(6)))
        policy.pause()
        XCTAssertFalse(policy.accepts(id: latest.id, remembered: devices, now: now.addingTimeInterval(60)))
        policy.excluded.insert(latest.id)
        policy.resume()
        XCTAssertEqual(policy.preferred(in: devices)?.id, prior.id)
        XCTAssertFalse(policy.accepts(id: latest.id, remembered: devices))
    }

    func testManualSwitchSuppressesPreviousDeviceUntilNewConnectionSucceeds() {
        let old = saved(name: "KB06")
        let prior = saved(name: "HK90_4B04", offset: -20)
        let selected = saved(prior.id, name: prior.name, offset: 20)
        var policy = BIOAutoConnectionPolicy()
        XCTAssertTrue(policy.accepts(id: old.id, remembered: [old, prior], now: now))
        policy.failed(old.id, now: now)
        policy.pause()
        XCTAssertFalse(policy.accepts(id: old.id, remembered: [old, prior], now: now.addingTimeInterval(3600)))
        XCTAssertFalse(policy.accepts(id: prior.id, remembered: [old, prior], now: now))
        policy.resume()
        XCTAssertTrue(policy.accepts(id: selected.id, remembered: [old, selected], now: now))
        XCTAssertFalse(policy.accepts(id: old.id, remembered: [old, selected], now: now))
    }

    func testRepeatedFailuresBackOffAndDuplicateAdvertisementsCannotBypassCooldown() {
        let device = saved()
        var policy = BIOAutoConnectionPolicy()
        var time = now
        for expected: TimeInterval in [5, 15, 60, 300, 300] {
            XCTAssertEqual(policy.failed(device.id, now: time), expected)
            for _ in 0..<5 {
                XCTAssertFalse(policy.accepts(id: device.id, remembered: [device], now: time))
            }
            XCTAssertFalse(policy.accepts(id: device.id, remembered: [device], now: time.addingTimeInterval(expected - 0.1)))
            time = time.addingTimeInterval(expected)
            XCTAssertTrue(policy.accepts(id: device.id, remembered: [device], now: time))
        }
    }

    func testSuccessfulConnectionResetsFailureBackoff() {
        let device = saved()
        let id = device.id
        var policy = BIOAutoConnectionPolicy()
        policy.failed(id, now: now)
        policy.failed(id, now: now)
        policy.succeeded(id)
        XCTAssertTrue(policy.accepts(id: id, remembered: [device], now: now))
        XCTAssertEqual(policy.failed(id, now: now), 5)
    }

    func testCachedReconnectFailureFallsBackToAdvertisementsUntilSuccess() {
        var policy = BIOAutoConnectionPolicy()
        let device = saved()
        XCTAssertTrue(policy.canRetrieve(device.id))
        policy.failed(device.id, now: now)
        XCTAssertFalse(policy.canRetrieve(device.id))
        XCTAssertTrue(policy.accepts(id: device.id, remembered: [device], now: now.addingTimeInterval(6)))
        XCTAssertFalse(policy.accepts(id: UUID(), remembered: [device], now: now.addingTimeInterval(6)))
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
        XCTAssertFalse(restored.accepts(id: device.id, remembered: [device], now: now))
        restored.resume()
        XCTAssertFalse(restored.accepts(id: device.id, remembered: [device], now: now))
        restored.excluded.remove(device.id)
        storage.saveBIOAutoExclusions(restored.excluded)
        XCTAssertTrue(storage.loadBIOAutoExclusions().isEmpty)
        XCTAssertTrue(restored.accepts(id: device.id, remembered: [device], now: now))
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
