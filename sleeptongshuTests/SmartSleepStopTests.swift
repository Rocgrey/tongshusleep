import XCTest
@testable import sleeptongshu

final class SmartSleepStopTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private func time(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
    private func stage(_ kind: SleepStage, _ from: Double, _ to: Double) -> SleepSegment {
        SleepSegment(stage: kind, start: time(from), end: time(to))
    }

    func testContiguousStagesFadeWithoutRestartingOnRepeat() {
        var rule = SmartSleepStop(started: start)
        let segments = [stage(.light, -600, 180), stage(.deep, 180, 300)]
        rule.evaluate(segments, now: time(350))
        XCTAssertEqual(rule.evidence, .stages)
        rule.evaluate(segments, now: time(440))
        XCTAssertEqual(rule.gain(at: time(440)), 0.5, accuracy: 0.001)
        rule.evaluate(segments, now: time(529))
        rule.refresh(at: time(531))
        XCTAssertEqual(rule.gain(at: time(531)), 0)
    }

    func testMissingOldFutureInterruptedOrAmbiguousRecordsStayOnTimer() {
        let inputs: [[SleepSegment]?] = [
            nil, [], [stage(.light, -500, 120)], [stage(.light, 0, 300)],
            [stage(.light, 0, 660)], [stage(.awake, 200, 600)],
            [stage(.light, 0, 490), stage(.unobserved, 490, 600)],
            [stage(.light, 0, 350), stage(.rem, 351, 600)],
            [stage(.awake, 0, 400), stage(.light, 300, 600)]
        ]
        for input in inputs {
            var rule = SmartSleepStop(started: start)
            rule.evaluate(input, now: time(600))
            XCTAssertNil(rule.evidence)
            XCTAssertEqual(rule.gain(at: time(800)), 1)
        }
    }

    func testWearRemovalAwakeningAndReadFailureCancelFade() {
        var rule = SmartSleepStop(started: start)
        let segments = [stage(.light, 0, 300)]
        rule.evaluate(segments, now: time(300))
        rule.evaluate(segments + [stage(.awake, 300, 350)], now: time(350))
        XCTAssertNil(rule.fadeStart)
        rule.evaluate(segments, now: time(380))
        rule.evaluate(nil, now: time(390))
        XCTAssertNil(rule.fadeStart)
        rule.evaluate(segments, now: time(400))
        rule.receive(.wear, value: 2, now: time(410))
        rule.evaluate(segments, now: time(411))
        XCTAssertNil(rule.fadeStart)
        rule.receive(.wear, value: 1, now: time(440))
        rule.evaluate([stage(.light, 0, 520)], now: time(520))
        XCTAssertNil(rule.fadeStart)
    }

    func testEstimateRequiresRepeatedSleepMotionAndPulseAndYieldsToStages() {
        var rule = SmartSleepStop(started: start)
        var noMotion = rule
        var noPulse = rule
        for i in 0...5 {
            let date = time(Double(i * 60))
            let bpm = [76, 75, 73, 66, 67, 65][i]
            rule.receive(.movement, value: 0, now: date)
            rule.receive(.pulse, value: bpm, now: date)
            noMotion.receive(.pulse, value: bpm, now: date)
            noPulse.receive(.movement, value: 0, now: date)
        }
        noMotion.evaluate([], now: time(305))
        noPulse.evaluate([], now: time(305))
        XCTAssertNil(noMotion.evidence)
        XCTAssertNil(noPulse.evidence)
        rule.evaluate([], now: time(305))
        XCTAssertEqual(rule.evidence, .estimated)
        var stale = rule
        stale.refresh(at: time(400))
        XCTAssertNil(stale.evidence)
        var moving = rule
        moving.receive(.movement, value: 10, now: time(315))
        XCTAssertNil(moving.evidence)
        rule.evaluate([stage(.awake, 0, 310)], now: time(320))
        XCTAssertNil(rule.evidence)
    }

    func testPlaybackParserIncludesAwakeAndUnwornAcrossMidnight() throws {
        let rows: [[String: Any]] = [
            ["start": "2026-12-22 23:55:00", "end": "2026-12-23 00:01:00", "type": 2],
            ["start": "2026-12-23 00:01:00", "end": "2026-12-23 00:02:00", "type": 1],
            ["start": "2026-12-23 00:02:00", "end": "2026-12-23 00:04:00", "type": 5]
        ]
        let parsed = try XCTUnwrap(QCBandSleep.playbackSegments([rows], now: start))
        XCTAssertEqual(parsed.map(\.stage), [.light, .awake, .unobserved])
        XCTAssertNil(QCBandSleep.playbackSegments([rows + [[:]]], now: start))
    }

    @MainActor func testNoBandTogglePauseAndResumeKeepTimer() async throws {
        let audio = WhiteNoisePlayer.shared
        let original = audio.smartStop
        defer { audio.stop(); audio.smartStop = original }
        audio.smartStop = true
        await audio.start(minutes: 15)
        let deadline = try XCTUnwrap(audio.deadline)
        XCTAssertTrue(audio.playing)
        XCTAssertNil(audio.sleepEvidence)
        audio.pause()
        XCTAssertTrue(audio.resume())
        audio.smartStop = false
        XCTAssertEqual(audio.deadline, deadline)
        audio.stop()
        XCTAssertNil(audio.deadline)
    }
}
