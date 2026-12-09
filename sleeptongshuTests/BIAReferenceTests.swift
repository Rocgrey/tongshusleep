import XCTest
@testable import sleeptongshu

final class BIAReferenceTests: XCTestCase {
    func testScreenshotRangesAndUnitsAreNotMixed() {
        let expected: [BIAMetric: [Double]] = [
            .bodyFatPercentage: [10, 20], .bodyWaterPercentage: [55, 60], .visceralFatLevel: [10, 15],
            .boneMassKg: [3, 4], .bmrKcal: [1500, 1800], .phaseAngleDeg: [5.7, 7],
            .naKRatio: [1, 2], .bmi: [18.5, 24, 28], .bodyCellMassIndex: [11, 15], .proteinFactor: [2.8, 3.8]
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
        XCTAssertEqual(reference.index(for: 20), 1)
        XCTAssertEqual(reference.index(for: 20.01), 2)
        XCTAssertEqual(BIAMetric.bodyFatPercentage.conclusion(for: 15), "请继续保持")
        XCTAssertEqual(BIAMetric.bodyFatPercentage.advice(for: 15), "请继续保持")
        XCTAssertEqual(reference.status(for: 25), "偏高")
        XCTAssertEqual(BIAMetric.bodyFatPercentage.conclusion(for: 25), BIAReferenceCatalog.entry(.bodyFatPercentage)?.band("偏高")?.conclusion)
        XCTAssertNotEqual(BIAMetric.bodyFatPercentage.advice(for: 25), "请继续保持")
        XCTAssertEqual(BIAMetric.visceralFatLevel.conclusion(for: 4.69), "请继续保持")
        XCTAssertEqual(BIAMetric.visceralFatLevel.reference?.status(for: 10), "偏高")
        XCTAssertEqual(BIAMetric.visceralFatLevel.reference?.status(for: 15), "超高")
        XCTAssertEqual(BIAMetric.bmi.reference?.status(for: 24), "超重")
        XCTAssertEqual(BIAMetric.bmi.reference?.status(for: 28), "肥胖")
        XCTAssertEqual(BIAMetric.phaseAngleDeg.reference?.status(for: 7.01), "良好")
        // Real proto Float boundaries must agree with the two-decimal number in the UI.
        XCTAssertEqual(BIAMetric.phaseAngleDeg.conclusion(for: Double(Float(5.7))), "请继续保持")
        XCTAssertEqual(BIAMetric.bodyFatPercentage.conclusion(for: 9.996), "请继续保持")
        XCTAssertEqual(BIAMetric.bodyFatPercentage.conclusion(for: 9.994), BIAReferenceCatalog.entry(.bodyFatPercentage)?.band("偏低")?.conclusion)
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
    func testReferenceGroupRangesAreAppliedAndEducationStaysNonDiagnostic() {
        XCTAssertEqual(BIAReference.reference(for: .bodyFatPercentage, sex: .male)?.boundaries, [10, 20])
        XCTAssertEqual(BIAReference.reference(for: .bodyFatPercentage, sex: .female)?.boundaries, [20, 28])
        XCTAssertEqual(BIAReference.reference(for: .bodyWaterPercentage, sex: .female)?.boundaries, [50, 55])
        XCTAssertEqual(BIAReference.reference(for: .boneMassKg, sex: .female)?.boundaries, [2.5, 3.5])
        XCTAssertEqual(BIAReference.reference(for: .bmrKcal, sex: .female)?.boundaries, [1200, 1500])
        XCTAssertEqual(BIAReference.reference(for: .bodyCellMassIndex, sex: .female)?.boundaries, [9.5, 13])
        XCTAssertNil(BIAReference.reference(for: .bodyFatPercentage, sex: .unspecified))
        XCTAssertEqual(BIAMetric.bodyFatPercentage.conclusion(for: 30), BIAReferenceCatalog.entry(.bodyFatPercentage)?.band("偏高")?.conclusion)
        XCTAssertEqual(BIAMetric.bodyFatPercentage.advice(for: 15), "请继续保持")
        XCTAssertEqual(BIAMetric.naKRatio.conclusion(for: 2.31), BIAReferenceCatalog.entry(.naKRatio)?.band("偏高")?.conclusion)
        XCTAssertFalse(BIAMetric.muscleMassKg.advice(for: 40.24).contains("无健康风险"))
        XCTAssertFalse(BIAMetric.fatFreeMassKg.advice(for: 41.84).contains("1.2"))
        XCTAssertTrue(BIAMetric.bmi.rangeExplanation.contains("科普参考"))
    }
    func testCatalogKeepsAllOriginalEntriesAndNumberedAdviceWithoutInventingMissingText() throws {
        for metric in BIAMetric.allCases {
            let entry = try XCTUnwrap(BIAReferenceCatalog.entry(metric), metric.title)
            XCTAssertFalse(entry.explanation.isEmpty, metric.title)
            if let reference = metric.reference {
                XCTAssertEqual(entry.bands.map(\.label), reference.labels, metric.title)
            }
        }
        let text = BIAMetric.bodyFatPercentage.advice(for: 30)
        XCTAssertTrue(text.hasPrefix("1. 减少精制碳水"))
        XCTAssertTrue(text.contains("\n4. 规律排便"))
        XCTAssertEqual(BIAMetric.naKRatio.advice(for: 0.8), "参数表未提供该档建议")
        XCTAssertEqual(BIAMetric.bmi.reference?.labels, ["偏瘦", "正常", "超重", "肥胖"])
        XCTAssertEqual(BIAMetric.bodyWaterPercentage.reference?.status(for: 57), "正常")
        for metric in BIAMetric.allCases {
            XCTAssertNil(BIAReference.reference(for: metric, sex: .male, age: 16))
        }
        XCTAssertEqual(BIAMetric.bmi.conclusion(for: 26, age: 16), "已记录 · 暂无可比范围")
    }
    func testParameterSheetIncludesUpperLimitsAndLeavesUnknownReferenceGroupUnclassified() throws {
        for sex in [HealthReferenceSex.male, .female] {
            for metric in BIAMetric.allCases {
                guard let reference = BIAReference.reference(for: metric, sex: sex), reference.includesUpperBoundary else { continue }
                let upper = try XCTUnwrap(reference.boundaries.last)
                XCTAssertEqual(metric.conclusion(for: upper, sex: sex), "请继续保持", metric.title)
                XCTAssertNotEqual(metric.conclusion(for: upper + 0.01, sex: sex), "请继续保持", metric.title)
            }
        }
        XCTAssertEqual(BIAMetric.proteinFactor.conclusion(for: 3.8), "请继续保持")
        XCTAssertEqual(BIAMetric.bodyFatPercentage.conclusion(for: 15, sex: .unspecified), "已记录 · 暂无可比范围")
    }
}
