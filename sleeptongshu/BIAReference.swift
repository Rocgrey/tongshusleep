import Foundation

/// Educational comparison ranges transcribed from the supplied BIA parameter sheet.
/// They are not a validated clinical standard and depend on the selected reference group.
struct BIAReference: Equatable, Sendable {
    let boundaries: [Double]
    let labels: [String]
    let referenceIndex: Int
    let population: String
    var includesUpperBoundary = false

    static func reference(for metric: BIAMetric, sex: HealthReferenceSex, age: Int? = nil) -> Self? {
        if let age, age < 18 { return nil }
        let group = sex == .female ? "女性参考组" : "男性参考组"
        switch metric {
        case .bodyFatPercentage:
            guard sex != .unspecified else { return nil }
            return three(sex == .female ? 20 : 10, sex == .female ? 28 : 20, group)
        case .bodyWaterPercentage:
            guard sex != .unspecified else { return nil }
            return three(sex == .female ? 50 : 55, sex == .female ? 55 : 60, group)
        case .visceralFatLevel:
            return Self(boundaries: [10, 15], labels: ["正常", "偏高", "超高"], referenceIndex: 0, population: "参数表参考")
        case .boneMassKg:
            guard sex != .unspecified else { return nil }
            return three(sex == .female ? 2.5 : 3, sex == .female ? 3.5 : 4, group)
        case .bmrKcal:
            guard sex != .unspecified else { return nil }
            return three(sex == .female ? 1200 : 1500, sex == .female ? 1500 : 1800, group)
        case .phaseAngleDeg:
            return Self(boundaries: [5.7, 7], labels: ["偏低", "正常", "良好"], referenceIndex: 1, population: "参数表参考", includesUpperBoundary: true)
        case .naKRatio: return three(1, 2, "参数表参考")
        case .proteinFactor: return three(2.8, 3.8, "参数表参考")
        case .bmi:
            return Self(boundaries: [18.5, 24, 28], labels: ["偏瘦", "正常", "超重", "肥胖"], referenceIndex: 1, population: "参数表参考")
        case .bodyCellMassIndex:
            guard sex != .unspecified else { return nil }
            return three(sex == .female ? 9.5 : 11, sex == .female ? 13 : 15, group)
        // The supplied sheet uses percentages for muscle and fat-free mass, while the
        // protocol reports kg. Never compare values with incompatible units.
        default: return nil
        }
    }

    private static func three(_ lower: Double, _ upper: Double, _ population: String) -> Self {
        Self(boundaries: [lower, upper], labels: ["偏低", "正常", "偏高"], referenceIndex: 1, population: population, includesUpperBoundary: true)
    }

    func index(for value: Double) -> Int? {
        guard value.isFinite, value >= 0 else { return nil }
        let displayed = Self.roundedForDisplay(value)
        return boundaries.indices.first(where: { displayed < boundaries[$0] || (includesUpperBoundary && $0 == referenceIndex && displayed == boundaries[$0]) }) ?? boundaries.count
    }

    func status(for value: Double) -> String? {
        guard let index = index(for: value) else { return nil }
        return labels[index]
    }

    func markerFraction(for value: Double) -> Double? {
        guard let index = index(for: value), let first = boundaries.first, let last = boundaries.last else { return nil }
        let value = Self.roundedForDisplay(value)
        let lower = referenceIndex == 0 ? 0 : max(0, first - (boundaries[1] - first))
        let edges = [lower] + boundaries + [last + (last - boundaries[boundaries.count - 2])]
        let fraction = (value - edges[index]) / (edges[index + 1] - edges[index])
        return (Double(index) + min(1, max(0, fraction))) / Double(labels.count)
    }

    var sourceDescription: String {
        "范围参考随附参数表（\(population)）。适用人群、固件及测量条件可能不同，仅作科普参考，非诊断。数值按页面显示精度对照；指标仍以设备原始记录为准。"
    }

    static func roundedForDisplay(_ value: Double) -> Double {
        (value * 100).rounded(.toNearestOrEven) / 100
    }
}

extension BIAMetric {
    var reference: BIAReference? { BIAReference.reference(for: self, sex: .male) }

    func conclusion(for value: Double?, sex: HealthReferenceSex = .male, age: Int? = nil) -> String {
        guard let value, accepts(value) else { return "暂无结果 · 等待设备返回" }
        guard let reference = BIAReference.reference(for: self, sex: sex, age: age), let index = reference.index(for: value) else {
            return "已记录 · 暂无可比范围"
        }
        if index == reference.referenceIndex { return "请继续保持" }
        return BIAReferenceCatalog.entry(self)?.band(reference.labels[index])?.resultText ?? "参数表未提供结果说明"
    }

    func advice(for value: Double?, sex: HealthReferenceSex = .male, age: Int? = nil) -> String {
        guard let value, accepts(value) else { return "完成测量并读取报告后查看；缺失值不以零代替。" }
        guard let reference = BIAReference.reference(for: self, sex: sex, age: age), let index = reference.index(for: value) else {
            return "暂无可比范围，不作分档建议。"
        }
        if index == reference.referenceIndex { return "请继续保持" }
        return BIAReferenceCatalog.entry(self)?.band(reference.labels[index])?.adviceText ?? "参数表未提供该档建议"
    }

    var rangeExplanation: String {
        if self == .muscleMassKg || self == .fatFreeMassKg {
            return "参数表范围单位为百分比，协议返回 kg，不能直接比较。保留真实质量和历史报告，不套用百分比阈值。"
        }
        if BIAReference.reference(for: self, sex: .male) != nil || BIAReference.reference(for: self, sex: .female) != nil {
            return "参考值来自随附参数表。范围仅作科普参考，不是诊断标准；测量算法和适用条件可能不同。"
        }
        return "参数表未提供可直接比较的范围，保留设备返回值和历史记录，不补造高低结论。"
    }
}
