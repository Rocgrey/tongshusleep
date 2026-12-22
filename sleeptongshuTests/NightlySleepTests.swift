import XCTest
import SwiftData
import UserNotifications
@testable import sleeptongshu

@MainActor final class NightlySleepTests: XCTestCase {
    private let now = ISO8601DateFormatter().date(from: "2026-12-03T10:00:00Z")!
    private func record(source: SleepDataSource, hours: Double = 6, daysAgo: Int = 0) -> SleepRecord {
        let end = now.addingTimeInterval(-Double(daysAgo) * 86400 - 3600)
        return SleepRecord(.init(id: UUID(), start: end.addingTimeInterval(-hours * 3600), end: end, source: source,
            segments: [], heartSamples: [], averageHeartRate: nil, averageSpO2: nil, averageRespiratoryRate: nil, note: ""))
    }
    func testExamplesStopForActualSelectedSourceIncludingObservationOnly() {
        let samples = SampleSleepRecords.makeMonth(now: now)
        XCTAssertTrue(NightlySleepPolicy.showsExample(source: .device, records: samples))
        XCTAssertTrue(NightlySleepPolicy.showsExample(source: .all, records: []))
        XCTAssertTrue(NightlySleepPolicy.showsExample(source: .health, records: []))
        XCTAssertTrue(NightlySleepPolicy.showsExample(source: .health, records: samples))
        let health = record(source: .healthKit)
        XCTAssertTrue(NightlySleepPolicy.showsExample(source: .device, records: [health]))
        XCTAssertFalse(NightlySleepPolicy.showsExample(source: .health, records: [health]))
        XCTAssertFalse(NightlySleepPolicy.showsExample(source: .all, records: [health]))
        let band = record(source: .band)
        XCTAssertFalse(NightlySleepPolicy.showsExample(source: .device, records: samples + [band]))
        let observation = record(source: .band, hours: 0)
        XCTAssertFalse(NightlySleepPolicy.showsExample(source: .device, records: [observation]))
        XCTAssertTrue(NightlySleepPolicy.showsExample(source: .health, records: [observation]))
        XCTAssertFalse(NightlySleepPolicy.showsExample(source: .health, records: [record(source: .healthKit, hours: 0)]))
    }
    func testDisplayExamplesCannotBeUploadedOrAppearInSwiftData() throws {
        let container = try ModelContainer(for: SleepRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let examples = SampleSleepRecords.makeMonth(now: now)
        XCTAssertEqual(examples.count, 30)
        for example in examples {
            XCTAssertEqual(example.source, .sample)
            XCTAssertThrowsError(try SleepUploadRequest(record: example))
        }
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<SleepRecord>()), 0)
    }
    func testAdviceTitlesRemainBriefWithoutChangingEvidence() {
        for records in [[], [record(source: .band)]] {
            let advice = NightlySleepPolicy.advice(records: records, assessment: nil, goal: 8, now: now)
            XCTAssertTrue((8...12).contains(advice.title.count))
            XCTAssertFalse(advice.reason.isEmpty)
        }
    }
    func testAdviceIgnoresSampleFutureStaleAndPhoneEstimates() {
        let samples = SampleSleepRecords.makeMonth(now: now)
        let future = record(source: .band, daysAgo: -1)
        let stale = record(source: .band, daysAgo: 10)
        let phone = record(source: .phone)
        let advice = NightlySleepPolicy.advice(records: samples + [future, stale, phone], assessment: nil, goal: 8, now: now)
        XCTAssertTrue(advice.reason.contains("通用"))
        XCTAssertFalse(advice.reason.contains("短于"))
    }
    func testAdviceComparesOneSourceToPersonalGoalAndDoesNotSumOverlaps() {
        let band = record(source: .band), health = record(source: .healthKit)
        let advice = NightlySleepPolicy.advice(records: [band, health], assessment: nil, goal: 8, now: now)
        XCTAssertTrue(advice.reason.contains("6小时0分"))
        XCTAssertTrue(advice.reason.contains("个人目标"))
        XCTAssertEqual(advice.practice, .breathing)
        XCTAssertTrue(NightlySleepPolicy.advice(records: [band], assessment: nil, goal: .nan, now: now).reason.contains("通用"))
    }
    func testRecentQuestionnaireCanChooseSoundsButStaleOneDoesNot() {
        let result = PSQIResult(components: [0, 0, 0, 0, 0, 0, 0], efficiency: 90, hours: 7, concerns: [.waking])
        let recent = PSQIEntry(date: now, answers: [:], result: result)
        let advice = NightlySleepPolicy.advice(records: [], assessment: recent, goal: 8, now: now)
        XCTAssertEqual(advice.practice, .noise)
        XCTAssertTrue(advice.reason.contains("近一个月"))
        let stale = PSQIEntry(date: now.addingTimeInterval(-46 * 86400), answers: [:], result: result)
        XCTAssertEqual(NightlySleepPolicy.advice(records: [], assessment: stale, goal: 8, now: now).practice, .breathing)
    }
    func testBedtimeWindowHandlesMidnightAndLocalDSTClock() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let formatter = ISO8601DateFormatter()
        for text in ["2026-03-08T05:00:00Z", "2026-03-08T09:30:00Z", "2026-03-08T10:30:00Z"] {
            XCTAssertTrue(NightlySleepPolicy.isBedtime(now: formatter.date(from: text)!, bedtimeMinute: 1320, wakeMinute: 420, calendar: calendar))
        }
        XCTAssertFalse(NightlySleepPolicy.isBedtime(now: formatter.date(from: "2026-03-08T14:00:00Z")!, bedtimeMinute: 1320, wakeMinute: 420, calendar: calendar))
        XCTAssertEqual(NightlySleepPolicy.clock(1439), "23:59")
        XCTAssertEqual(NightlySleepPolicy.clock(1440), "00:00")
        XCTAssertEqual(NightlySleepPolicy.clock(-1), "23:59")
    }
    func testReminderCopyRoutesWithoutInventedSleepOrSensitiveMetrics() {
        let morning = SleepReminderContent.morning(), bedtime = SleepReminderContent.bedtime()
        XCTAssertEqual(morning.userInfo["route"] as? String, "sleep-summary")
        XCTAssertEqual(bedtime.userInfo["route"] as? String, "goodnight")
        XCTAssertTrue(morning.body.contains("同步"))
        XCTAssertFalse(morning.body.contains("已生成"))
        for notification in [morning, bedtime] {
            XCTAssertTrue(AppRoutes.valid(notification.userInfo["route"] as! String))
            XCTAssertFalse(notification.body.contains("心率"))
            XCTAssertFalse(notification.body.contains("深睡"))
        }
    }
    func testSelectedReminderDurationUsesOneLocalRequestAndGoodnightRoute() throws {
        for minutes in SleepReminderContent.snoozeMinutes {
            let request = try XCTUnwrap(SleepReminderContent.snooze(minutes: minutes))
            let trigger = try XCTUnwrap(request.trigger as? UNTimeIntervalNotificationTrigger)
            XCTAssertEqual(trigger.timeInterval, Double(minutes * 60))
            XCTAssertFalse(trigger.repeats)
            XCTAssertEqual(request.identifier, "goodnight-snooze")
            XCTAssertEqual(request.content.userInfo["route"] as? String, "goodnight")
        }
        for invalid in [-1, 0, 1, 100, Int.max] { XCTAssertNil(SleepReminderContent.snooze(minutes: invalid)) }
    }
    func testDisconnectedReminderSuggestsConnectionWithoutClaimingLiveStatus() throws {
        let request = try XCTUnwrap(SleepReminderContent.snooze(minutes: 15, needsBand: true))
        XCTAssertTrue(request.content.body.contains("连接手环"))
        XCTAssertTrue(request.content.body.contains("若已经连接"))
        XCTAssertEqual(request.content.userInfo["route"] as? String, "goodnight")
        XCTAssertFalse(try XCTUnwrap(SleepReminderContent.snooze(minutes: 15)).content.body.contains("连接手环"))
    }
}
