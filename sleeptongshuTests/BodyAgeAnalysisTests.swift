import XCTest
@testable import sleeptongshu

final class BodyAgeAnalysisTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian); value.timeZone = TimeZone(identifier: "America/Los_Angeles")!; return value
    }
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12))! }
    private func date(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))! }
    private func day(_ offset: Int, _ value: Double) -> HealthDay { .init(date: date(offset), value: value, count: 1) }
    private func report(_ input: [HealthMetric: [HealthDay]], sex: HealthReferenceSex = .male, workouts: [HealthWorkoutRecord] = [], sleep: [SleepPayload] = []) -> BodyAgeReport {
        BodyAgeAnalysis.report(input, actualAge: 42, sex: sex, workouts: workouts, sleep: sleep, now: now, calendar: calendar)
    }
    private func workout(_ id: String, _ title: String, offset: Int, minutes: Double, hour: Double = 9) -> HealthWorkoutRecord {
        let start = date(offset).addingTimeInterval(hour * 3600)
        return .init(id: id, title: title, start: start, end: start.addingTimeInterval(minutes * 60), minutes: minutes)
    }

    func testAllRequestedMetricsAreVisibleAndRelevantDataChangesResult() throws {
        let input: [HealthMetric: [HealthDay]] = [.sleep: [day(-1, 7)], .steps: [day(-1, 7000)], .exercise: [day(-2, 30)],
            .vo2: [day(-10, 45)], .restingHeart: [day(-1, 58)], .bmi: [day(-20, 23)], .bodyFat: [day(-25, 22)],
            .height: [day(-60, 172)], .weight: [day(-60, 68)], .distance: [day(-1, 5)], .activeEnergy: [day(-1, 350)]]
        let value = report(input)
        XCTAssertNotNil(value.estimate)
        for key in ["sleep", "steps", "exercise", "vo2", "bmi", "bodyFat", "height", "weight", "running", "cycling", "strength"] {
            XCTAssertTrue(value.factors.contains { $0.id == key }, key)
        }
        XCTAssertEqual(value.factors.first { $0.id == "height" }?.value, 172)
        XCTAssertNil(value.factors.first { $0.id == "height" }?.score)
        var changed = input; changed[.vo2] = [day(-10, 12)]; changed[.exercise] = [day(-2, 0)]
        XCTAssertGreaterThan(try XCTUnwrap(value.estimate?.score), try XCTUnwrap(report(changed).estimate?.score))
    }

    func testMissingZeroFutureAndInvalidDataStayDistinct() {
        let value = report([.steps: [day(-1, 0), day(0, 8000), day(1, 9000), day(-20, 8000)],
                            .restingHeart: [day(-1, .nan)], .bmi: [day(-40, 23)]])
        XCTAssertEqual(value.factors.first { $0.id == "steps" }?.value, 0)
        XCTAssertEqual(value.factors.first { $0.id == "steps" }?.count, 1)
        XCTAssertNil(value.factors.first { $0.id == "bmi" }?.value)
        XCTAssertNil(value.factors.first { $0.id == "restingHeart" }?.value)
        XCTAssertNil(value.estimate)
        XCTAssertTrue(value.trend.allSatisfy { $0.date < date(-1) })
    }

    func testExercisePriorityPreventsRepeatedStepsDistanceAndEnergyCredit() throws {
        let input: [HealthMetric: [HealthDay]] = [.sleep: [day(-1, 7)], .exercise: [day(-1, 20)]]
        let base = report(input)
        var added = input; added[.steps] = [day(-1, 10000)]; added[.distance] = [day(-1, 10)]; added[.activeEnergy] = [day(-1, 900)]
        let value = report(added, workouts: [workout("run", "跑步", offset: -1, minutes: 90)])
        XCTAssertEqual(try XCTUnwrap(value.estimate?.score), try XCTUnwrap(base.estimate?.score), accuracy: 0.001)
        XCTAssertNil(value.factors.first { $0.id == "steps" }?.score)
        XCTAssertNil(value.factors.first { $0.id == "training" }?.score)
        XCTAssertNil(value.factors.first { $0.id == "running" }?.score)
    }

    func testWorkoutsDeduplicateOverlapAndRetainTypedTraining() {
        let run = workout("run", "跑步", offset: -1, minutes: 40)
        let duplicateSource = workout("other-device", "跑步", offset: -1, minutes: 30)
        let cycle = workout("bike", "骑行", offset: -2, minutes: 50)
        let strength = workout("strength", "力量训练", offset: -3, minutes: 20)
        let overnight = workout("overnight", "骑行", offset: -2, minutes: 120, hour: 23)
        let value = report([:], workouts: [run, run, duplicateSource, cycle, strength, overnight])
        XCTAssertEqual(value.factors.first { $0.id == "training" }?.value, 110)
        XCTAssertEqual(value.factors.first { $0.id == "running" }?.value, 40)
        XCTAssertEqual(value.factors.first { $0.id == "cycling" }?.value, 50)
        XCTAssertEqual(value.factors.first { $0.id == "strength" }?.value, 20)
        XCTAssertEqual(value.factors.first { $0.id == "strength" }?.count, 1)
    }

    func testHRVRequiresDistinctBaselineDaysAndBodyFatNeedsReferenceGroup() {
        var values = Array(repeating: day(-10, 40), count: 10) + [day(-1, 50)]
        XCTAssertNil(report([.hrv: values]).factors.first { $0.id == "hrv" }?.score)
        values = (8...15).map { day(-$0, 40) } + [day(-1, 50)]
        XCTAssertNotNil(report([.hrv: values]).factors.first { $0.id == "hrv" }?.score)
        let noGroup = report([.vo2: [day(-1, 40)], .bodyFat: [day(-1, 20)]], sex: .unspecified)
        XCTAssertEqual(noGroup.factors.first { $0.id == "bodyFat" }?.value, 20)
        XCTAssertTrue(noGroup.factors.allSatisfy { $0.score == nil })
    }

    func testHistoricalTrendCannotSeeFutureMeasurementsOrInventDailyPoints() throws {
        let old: [HealthMetric: [HealthDay]] = [.sleep: [day(-10, 7)], .steps: [day(-10, 7000)]]
        var new = old; new[.vo2] = [day(-1, 55)]
        let before = try XCTUnwrap(report(old).trend.first { $0.date == date(-10) })
        let after = try XCTUnwrap(report(new).trend.first { $0.date == date(-10) })
        XCTAssertEqual(before.age, after.age)
        XCTAssertEqual(report(old).trend.count, 1)
        XCTAssertTrue(report(old).trend.allSatisfy { $0.date < calendar.startOfDay(for: now) })
    }

    func testOldWorkoutSnapshotDecodesWithoutNewMetadata() throws {
        let record = workout("old", "力量训练", offset: -1, minutes: 30)
        let data = try JSONEncoder().encode(record)
        let decoded = try JSONDecoder().decode(HealthWorkoutRecord.self, from: data)
        XCTAssertNil(decoded.activity); XCTAssertNil(decoded.sourceID)
        XCTAssertEqual(report([:], workouts: [decoded]).factors.first { $0.id == "strength" }?.value, 30)
    }

    func testRegularityUsesMainSleepAcrossMidnightAndLeavesBedOnlyEmpty() {
        func night(_ offset: Int, hour: Double) -> SleepPayload {
            let start = date(offset).addingTimeInterval(hour * 3600)
            let end = start.addingTimeInterval(7.5 * 3600)
            return SleepPayload(id: UUID(), start: start, end: end, source: .healthKit,
                                segments: [.init(stage: .unspecified, start: start, end: end)], heartSamples: [],
                                averageHeartRate: nil, averageSpO2: nil, averageRespiratoryRate: nil, note: "Test fixture")
        }
        let nights = [night(-5, hour: 23.9), night(-3, hour: 24.1), night(-2, hour: 23.9)]
        let value = report([:], sleep: nights)
        XCTAssertLessThan(value.factors.first { $0.id == "regularity" }?.value ?? 999, 30)
        let empty = nights.map { record -> SleepPayload in
            var changed = record; changed.segments = [.init(stage: .inBed, start: record.start, end: record.end)]; return changed
        }
        XCTAssertNil(report([:], sleep: empty).factors.first { $0.id == "regularity" }?.value)
    }
}
