import XCTest
@testable import sleeptongshu

final class BIAReferenceTests: XCTestCase {
    func testScreenshotRangesAndUnitsAreNotMixed() {
        let expected: [BIAMetric: [Double]] = [
            .bodyFatPercentage: [10, 20], .bodyWaterPercentage: [55, 60], .visceralFatLevel: [10, 14],
            .boneMassKg: [3, 4], .bmrKcal: [1500, 1800], .phaseAngleDeg: [5.7, 7],
            .naKRatio: [1, 2], .bmi: [18.5, 24, 28], .bodyCellMassIndex: [11, 15]
        ]
        for metric in BIAMetric.allCases { XCTAssertEqual(metric.reference?.boundaries, expected[metric], metric.title) }
        XCTAssertNil(BIAMetric.muscleMassKg.reference)
        XCTAssertNil(BIAMetric.fatFreeMassKg.reference)
        XCTAssertTrue(BIAMetric.muscleMassKg.rangeExplanation.contains("不能直接比较"))
    }
    func testBoundaryClassificationAndKeepGoingAdvice() throws {
        let reference = try XCTUnwrap(BIAMetric.bodyFatPercentage.reference)
        XCTAssertEqual(reference.index(for: 9.99), 0)
        XCTAssertEqual(reference.index(for: 10), 1)
        XCTAssertEqual(reference.index(for: 19.99), 1)
        XCTAssertEqual(reference.index(for: 20), 2)
        XCTAssertEqual(BIAMetric.bodyFatPercentage.conclusion(for: 15), "请继续保持")
        XCTAssertEqual(BIAMetric.bodyFatPercentage.advice(for: 15), "请继续保持")
        XCTAssertEqual(reference.status(for: 25), "偏高")
        XCTAssertTrue(BIAMetric.bodyFatPercentage.conclusion(for: 25).contains("厂家说明"))
        XCTAssertNotEqual(BIAMetric.bodyFatPercentage.advice(for: 25), "请继续保持")
        XCTAssertEqual(BIAMetric.visceralFatLevel.conclusion(for: 4.69), "请继续保持")
        XCTAssertTrue(BIAMetric.visceralFatLevel.conclusion(for: 10).hasPrefix("偏高"))
        XCTAssertTrue(BIAMetric.bmi.conclusion(for: 24).hasPrefix("偏高"))
        XCTAssertTrue(BIAMetric.bmi.conclusion(for: 28).hasPrefix("更高"))
        // Real proto Float boundaries must agree with the two-decimal number in the UI.
        XCTAssertEqual(BIAMetric.phaseAngleDeg.conclusion(for: Double(Float(5.7))), "请继续保持")
        XCTAssertEqual(BIAMetric.bodyFatPercentage.conclusion(for: 9.996), "请继续保持")
        XCTAssertTrue(BIAMetric.bodyFatPercentage.conclusion(for: 9.994).hasPrefix("偏低"))
    }
    func testNoResultAndInvalidValuesNeverReceiveAClassification() throws {
        let reference = try XCTUnwrap(BIAMetric.bmi.reference)
        for invalid in [Double.nan, .infinity, -.infinity, -1] {
            XCTAssertNil(reference.index(for: invalid))
            XCTAssertNil(reference.markerFraction(for: invalid))
            XCTAssertNil(reference.status(for: invalid))
        }
        XCTAssertTrue(BIAMetric.bodyFatPercentage.conclusion(for: nil).contains("暂无结果"))
        XCTAssertTrue(BIAMetric.bodyFatPercentage.conclusion(for: 101).contains("暂无结果"))
        XCTAssertTrue(BIAMetric.muscleMassKg.conclusion(for: 42).contains("暂无可比范围"))
    }
    func testMarkersInterpolateClampAndNeverReverseAcrossBands() throws {
        for metric in BIAMetric.allCases {
            guard let reference = metric.reference else { continue }
            XCTAssertEqual(reference.markerFraction(for: 0), 0)
            XCTAssertEqual(reference.markerFraction(for: 999999), 1)
            for (index, boundary) in reference.boundaries.enumerated() {
                XCTAssertEqual(try XCTUnwrap(reference.markerFraction(for: boundary)), Double(index + 1) / Double(reference.labels.count), accuracy: 0.000001)
            }
            let positions = stride(from: 0.0, through: 3000, by: 0.5).compactMap { reference.markerFraction(for: $0) }
            XCTAssertEqual(positions, positions.sorted(), metric.title)
        }
    }
    func testManufacturerExplanationsAreStateSpecificAndDoNotInventMissingEvidence() {
        XCTAssertTrue(BIAMetric.bodyFatPercentage.advice(for: 30).contains("150分钟"))
        XCTAssertTrue(BIAMetric.bodyWaterPercentage.advice(for: 51).contains("1500–2000ml"))
        XCTAssertTrue(BIAMetric.bodyFatPercentage.conclusion(for: 5).contains("未提供"))
        XCTAssertFalse(BIAMetric.bodyFatPercentage.advice(for: 5).contains("150分钟"))
        XCTAssertTrue(BIAMetric.naKRatio.conclusion(for: 2.31).contains("不是血液钠钾浓度"))
        XCTAssertFalse(BIAMetric.muscleMassKg.advice(for: 40.24).contains("无健康风险"))
        XCTAssertFalse(BIAMetric.fatFreeMassKg.advice(for: 41.84).contains("1.2"))
        XCTAssertTrue(BIAMetric.bmi.rangeExplanation.contains("非诊断"))
    }
}
