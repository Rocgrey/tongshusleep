import XCTest
@testable import sleeptongshu

@MainActor final class SleepNightRatingTests: XCTestCase {
    private func record(_ source: SleepDataSource = .band, asleep: Int = 420, awake: Int = 60) -> SleepRecord {
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        let middle = start.addingTimeInterval(Double(awake) * 60)
        let end = middle.addingTimeInterval(Double(asleep) * 60)
        var segments: [SleepSegment] = []
        if awake > 0 { segments.append(.init(stage: .awake, start: start, end: middle)) }
        segments.append(.init(stage: .light, start: middle, end: end))
        return SleepRecord(.init(id: UUID(), start: start, end: end, source: source, segments: segments,
            heartSamples: [], note: "synthetic rating test"))
    }
    func testCompleteDeviceAndHealthRecordsShareTransparentReference() throws {
        for source in [SleepDataSource.band, .healthKit, .manual] {
            let rating = try XCTUnwrap(SleepNightRating(record: record(source)))
            XCTAssertEqual(rating.value, 87)
            XCTAssertEqual(rating.recordedSleepShare, 87)
            XCTAssertTrue(rating.help.body.hasPrefix("时长分"))
            XCTAssertFalse(rating.help.body.contains("小米"))
        }
        XCTAssertEqual(SleepNightRating(record: record(asleep: 480, awake: 0))?.value, 100)
        XCTAssertLessThan(try XCTUnwrap(SleepNightRating(record: record(asleep: 240, awake: 60))?.value), 87)
    }
    func testSamplesPhoneNapsAndMissingCoverageAreNotRated() {
        XCTAssertNil(SleepNightRating(record: record(.sample)))
        XCTAssertNil(SleepNightRating(record: record(.phone)))
        XCTAssertNil(SleepNightRating(record: record(asleep: 90)))
        XCTAssertNil(SleepNightRating(record: record(asleep: 961)))
        for stage in [SleepStage.unobserved, .inBed] {
            var payload = record().payload
            payload.segments[0].stage = stage
            XCTAssertNil(SleepNightRating(record: SleepRecord(payload)))
        }
        var payload = record().payload
        payload.segments = []
        XCTAssertNil(SleepNightRating(record: SleepRecord(payload)))
    }
    func testHealthReferenceNeverChangesPersistedOrUploadScore() throws {
        let value = record(.healthKit)
        let before = value.metadataData
        XCTAssertNil(value.score)
        XCTAssertNotNil(SleepNightRating(record: value))
        XCTAssertNil(value.score)
        XCTAssertEqual(value.metadataData, before)
        let upload = try JSONEncoder().encode(SleepUploadRequest(record: value))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: upload) as? [String: Any])
        XCTAssertNil(json["sleep_score"])
    }
}
