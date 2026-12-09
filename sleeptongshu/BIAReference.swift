import Foundation

/// Educational comparison ranges transcribed from the supplied BIA parameter sheet.
/// They are not a validated clinical standard and depend on the selected reference group.
struct BIAReference: Equatable, Sendable {
    let boundaries: [Double]
    let labels: [String]
    let referenceIndex: Int
    let population: String
    var includesUpperBoundary = false

    static func reference(for metric: BIAMetric, sex: HealthReferenceSex) -> Self? {
        let group = sex == .female ? "女性参考组" : "男性参考组"
        switch metric {
        case .bodyFatPercentage:
            guard sex != .unspecified else { return nil }
            return three(sex == .female ? 20 : 10, sex == .female ? 28 : 20, group)
        case .bodyWaterPercentage:
            guard sex != .unspecified else { return nil }
            return three(sex == .female ? 50 : 55, sex == .female ? 55 : 60, group)
        case .visceralFatLevel:
            return Self(boundaries: [10, 15], labels: ["参考内", "偏高", "偏高"], referenceIndex: 0, population: "参数表参考")
        case .boneMassKg:
            guard sex != .unspecified else { return nil }
            return three(sex == .female ? 2.5 : 3, sex == .female ? 3.5 : 4, group)
        case .bmrKcal:
            guard sex != .unspecified else { return nil }
            return three(sex == .female ? 1200 : 1500, sex == .female ? 1500 : 1800, group)
        case .phaseAngleDeg: return three(5.7, 7, "参数表参考")
        case .naKRatio: return three(1, 2, "参数表参考")
        case .proteinFactor: return three(2.8, 3.8, "参数表参考")
        case .bmi:
            return Self(boundaries: [18.5, 24, 28], labels: ["偏低", "参考内", "偏高", "偏高"], referenceIndex: 1, population: "参数表参考")
        case .bodyCellMassIndex:
            guard sex != .unspecified else { return nil }
            return three(sex == .female ? 9.5 : 11, sex == .female ? 13 : 15, group)
        // The supplied sheet uses percentages for muscle and fat-free mass, while the
        // protocol reports kg. Never compare values with incompatible units.
        default: return nil
        }
    }

    private static func three(_ lower: Double, _ upper: Double, _ population: String) -> Self {
        Self(boundaries: [lower, upper], labels: ["偏低", "参考内", "偏高"], referenceIndex: 1, population: population, includesUpperBoundary: true)
    }

    func index(for value: Double) -> Int? {
        guard value.isFinite, value >= 0 else { return nil }
        let displayed = Self.roundedForDisplay(value)
        return boundaries.indices.first(where: { displayed < boundaries[$0] || (includesUpperBoundary && $0 == referenceIndex && displayed == boundaries[$0]) }) ?? boundaries.count
    }

    func status(for value: Double) -> String? {
        guard let index = index(for: value) else { return nil }
        return index == referenceIndex ? "参考内" : labels[index]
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

    func conclusion(for value: Double?, sex: HealthReferenceSex = .male) -> String {
        guard let value, accepts(value) else { return "暂无结果 · 等待设备返回" }
        guard let reference = BIAReference.reference(for: self, sex: sex), let index = reference.index(for: value) else {
            return "已记录 · 暂无可比范围"
        }
        if index == reference.referenceIndex { return "请继续保持" }
        switch (self, index) {
        case (.bodyFatPercentage, 2): return "高于所选参考组区间；单次设备估算不能判断脂肪分布或代谢状况。"
        case (.bodyFatPercentage, 0): return "低于所选参考组区间；单次设备估算不能判断营养或身体状况。"
        case (.bodyWaterPercentage, 0): return "低于所选参考组区间；设备估算不能确认脱水或水分异常。"
        case (.bodyWaterPercentage, _): return "高于所选参考组区间；设备估算不能确认水肿或水分异常。"
        case (.visceralFatLevel, 1...): return "高于参数表参考范围；设备等级不是内脏脂肪影像或疾病检查。"
        case (.boneMassKg, 0): return "低于所选参考组区间；设备骨量估计不等于骨密度检查。"
        case (.boneMassKg, _): return "高于所选参考组区间；设备骨量估计不等于骨密度检查。"
        case (.bmrKcal, 0): return "低于所选参考组区间；设备估算不能独立判断代谢或能量需要。"
        case (.bmrKcal, _): return "高于所选参考组区间；请结合个人资料和重复测量理解。"
        case (.phaseAngleDeg, 0): return "低于参数表参考区间；单项设备结果不能判断细胞或营养状态。"
        case (.phaseAngleDeg, _): return "高于参数表参考区间；结合相同设备的连续记录观察。"
        case (.naKRatio, 0): return "低于参数表参考区间；这是模型比值，不是血液钠钾检测。"
        case (.naKRatio, _): return "高于参数表参考区间；这是模型比值，不是血液钠钾检测。"
        case (.bmi, 0): return "低于参数表成人参考区间；BMI 不能单独评价营养或身体组成。"
        case (.bmi, 2...): return "高于参数表成人参考区间；BMI 不能区分脂肪与肌肉。"
        case (.bodyCellMassIndex, 0): return "低于所选参考组区间；设备派生指标不能单独判断身体机能。"
        case (.bodyCellMassIndex, _): return "高于所选参考组区间；结合相同设备的多次记录观察。"
        case (.proteinFactor, 0): return "低于参数表参考区间；设备模型系数不等于蛋白质化验结果。"
        case (.proteinFactor, _): return "高于参数表参考区间；不能据此判断脱水或蛋白质摄入状况。"
        default: return "超出所选参考范围；设备估算仅供个人记录和科普参考。"
        }
    }

    func advice(for value: Double?, sex: HealthReferenceSex = .male) -> String {
        guard let value, accepts(value) else { return "完成测量并读取报告后查看；缺失值不以零代替。" }
        guard let reference = BIAReference.reference(for: self, sex: sex), let index = reference.index(for: value) else {
            return suggestion
        }
        if index == reference.referenceIndex { return "请继续保持" }
        switch self {
        case .bodyFatPercentage where index == 2:
            return "可逐步减少精制碳水，结合规律有氧和力量活动；按个人情况安排，不把设备值当作体重目标。"
        case .bodyFatPercentage:
            return "规律饮食并结合适量力量活动；如体重或食欲持续变化，可咨询专业人士。"
        case .bodyWaterPercentage:
            return "按日常需要规律饮水；限水或特殊饮食者遵循专业建议，不凭单次估算增减水量。"
        case .visceralFatLevel:
            return "保持规律饮食与活动，按相近条件复测；持续关注可咨询专业人士。"
        case .boneMassKg:
            return "保持均衡饮食和适量负重活动；关注骨骼健康时采用适当检查。"
        case .bmrKcal:
            return "将其作为设备估计留档，不用单次基础代谢值设定进食或热量限制。"
        case .phaseAngleDeg, .bodyCellMassIndex:
            return "保持均衡饮食、睡眠和量力活动；以同设备的连续记录观察变化。"
        case .naKRatio:
            return "不据此调整盐、钾或补充剂；饮食及用药遵循个人专业建议。"
        case .bmi:
            return "结合身高、体重、年龄及身体组成理解；不依据单次设备结果设定目标。"
        case .proteinFactor:
            return "按相近测量条件复测；不凭此项增减蛋白质、饮水或营养补充剂。"
        default:
            return suggestion
        }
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
