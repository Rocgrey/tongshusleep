import Foundation

/// Transcribed from the supplied vendor screenshots, not a validated clinical range.
/// No demographic or firmware-specific reference table was supplied with BIAOutput.
struct BIAReference: Equatable, Sendable {
    let boundaries: [Double]
    let labels: [String]
    let referenceIndex: Int
    let screenshot: String

    static func reference(for metric: BIAMetric) -> Self? {
        switch metric {
        case .bodyFatPercentage: three(10, 20, "IMG_2485")
        case .bodyWaterPercentage: three(55, 60, "IMG_2487")
        case .visceralFatLevel:
            Self(boundaries: [10, 14], labels: ["参考内", "偏高", "更高"], referenceIndex: 0, screenshot: "IMG_2488")
        case .boneMassKg: three(3, 4, "IMG_2489")
        case .bmrKcal: three(1500, 1800, "IMG_2490")
        case .phaseAngleDeg: three(5.7, 7, "IMG_2491")
        case .naKRatio: three(1, 2, "IMG_2493")
        case .bmi:
            Self(boundaries: [18.5, 24, 28], labels: ["偏低", "参考内", "偏高", "更高"], referenceIndex: 1, screenshot: "IMG_2494")
        case .bodyCellMassIndex: three(11, 15, "IMG_2495")
        // Vendor muscle and fat-free screenshots are percentages; wire values are kg.
        default: nil
        }
    }
    private static func three(_ lower: Double, _ upper: Double, _ screenshot: String) -> Self {
        Self(boundaries: [lower, upper], labels: ["偏低", "参考内", "偏高"], referenceIndex: 1, screenshot: screenshot)
    }
    func index(for value: Double) -> Int? {
        guard value.isFinite, value >= 0 else { return nil }
        let value = Self.roundedForDisplay(value)
        // Each band includes its lower bound and excludes its upper bound.
        return boundaries.firstIndex { value < $0 } ?? boundaries.count
    }
    func status(for value: Double) -> String? {
        guard let index = index(for: value) else { return nil }
        return index == referenceIndex ? "厂家参考内" : labels[index]
    }
    /// Equal-width categories match the vendor chart; interpolate numerically within each band.
    /// End bands have finite display extents. Outliers pin to the edge, never expand the range.
    func markerFraction(for value: Double) -> Double? {
        guard let index = index(for: value), let first = boundaries.first, let last = boundaries.last else { return nil }
        let value = Self.roundedForDisplay(value)
        let lower = referenceIndex == 0 ? 0 : max(0, first - (boundaries[1] - first))
        let edges = [lower] + boundaries + [last + (last - boundaries[boundaries.count - 2])]
        let fraction = (value - edges[index]) / (edges[index + 1] - edges[index])
        return (Double(index) + min(1, max(0, fraction))) / Double(labels.count)
    }
    var sourceDescription: String {
        "范围及对应说明转录自厂家截图 \(screenshot)。适用年龄、性别、固件及算法版本未提供，不是通用身体状态标准。厂家说明 · 科普参考，非诊断，以设备说明和专业意见为准。按页面两位小数对照，分界值归入右侧区间。‘请继续保持’指规律生活与记录习惯，不是要求维持当前体重或体脂数值。"
    }
    static func roundedForDisplay(_ value: Double) -> Double {
        // Protocol floats such as 5.7 decode to 5.6999998. Compare exactly what is shown.
        (value * 100).rounded(.toNearestOrEven) / 100
    }
}

extension BIAMetric {
    var reference: BIAReference? { BIAReference.reference(for: self) }

    func conclusion(for value: Double?) -> String {
        guard let value, accepts(value) else { return "暂无结果 · 等待设备返回" }
        guard let reference, let index = reference.index(for: value) else { return "已记录 · 暂无可比范围" }
        if index == reference.referenceIndex { return "请继续保持" }
        return manufacturerExplanation(for: value)?.conclusion ?? ((reference.status(for: value) ?? "已记录") + " · 厂家未提供该区间的详细说明。")
    }
    func advice(for value: Double?) -> String {
        guard let value, accepts(value) else { return "完成测量并读取报告后查看；不使用零值代替缺失结果。" }
        if let reference, reference.index(for: value) == reference.referenceIndex { return "请继续保持" }
        return manufacturerExplanation(for: value)?.advice ?? suggestion
    }
    var rangeExplanation: String {
        if let reference { return reference.sourceDescription }
        if self == .muscleMassKg || self == .fatFreeMassKg {
            return "厂家截图为百分比，SDK 返回的是 kg，不能直接比较。保留真实质量和历史报告，不套用截图百分比范围。"
        }
        return "厂家截图和接口未给出此项可用参考范围，保留真实数值与历史报告，不补造高低结论。"
    }

    /// Only states actually visible in the supplied screenshots have attributed text.
    /// Percent-only muscle/fat-free explanations are deliberately not applied to kg values.
    private func manufacturerExplanation(for value: Double) -> (conclusion: String, advice: String)? {
        guard let reference, let index = reference.index(for: value) else { return nil }
        switch (self, index) {
        case (.bodyFatPercentage, 2):
            return ("厂家说明：腹部、内脏脂肪易堆积，血脂、血糖异常及相关代谢风险可能上升。此说明不表示已检出这些情况。",
                "厂家一般成人建议：\n1. 减少精制碳水和添加糖，主食搭配粗粮，避免高油饮食。\n2. 每周至少150分钟中等强度有氧，配合适当力量训练。\n3. 厂家原文提到蛋白1.2g/kg体重，不应直接作为个人摄入处方；有特殊饮食限制时遵专业意见。\n4. 维持规律生活。")
        case (.bodyWaterPercentage, 0):
            return ("厂家说明将偏低与水分不足、头晕、乏力等情况联系。设备水分率估计不能确认脱水，也不能据此判断肾脏功能。",
                "厂家一般成人建议：\n1. 原文建议每日饮水1500–2000ml、少量多次；具体饮水量需结合个人情况，限水者遵专业意见。\n2. 减少高盐加工食品。\n3. 合理搭配蔬菜和水果。\n4. 运动后按实际需要补充水分，不据单次估计额外补充电解质。")
        case (.boneMassKg, 0):
            return ("厂家说明提到骨量不足与骨骼健康的关系。此项仅为设备估计，不等于骨密度，不能据此确认骨质疏松或骨折风险。",
                "厂家一般生活建议：\n1. 日常饮食合理搭配奶类、豆制品等食物。\n2. 量力进行适度抗阻活动，避免久坐。\n3. 钙和维生素D补充应结合实际需要，不根据手环骨量自行决定。")
        case (.bmrKcal, 0):
            return ("厂家说明将偏低与能量消耗较少、疲劳等情况联系；该设备估计不能确认代谢或免疫异常。", suggestion)
        case (.phaseAngleDeg, 0):
            return ("厂家说明将偏低与细胞代谢、恢复和营养状态联系。测量频率与适用人群未提供，不能据此判断细胞健康或慢性疾病风险。",
                "厂家一般生活建议：\n1. 日常饮食合理搭配优质蛋白、蔬菜和水果。\n2. 避免熬夜和久坐。\n3. 原文建议每日30分钟以上轻度活动，按身体情况量力安排，不作个体运动处方。")
        case (.naKRatio, 2):
            return ("厂家说明提到水钠潴留、血压及电解质变化等可能性。这里是阻抗模型估计，不是血液钠钾浓度，不能据此确认这些情况。",
                "厂家一般成人建议：\n1. 原文建议每日食盐不超过5g，减少咸菜、加工肉及高盐酱料。\n2. 合理搭配蔬菜与水果。\n3. 量力进行轻度运动。\n4. 不依据该设备比值增补钾或调整限盐、限钾要求；有肾脏疾病等情况时遵专业意见。")
        case (.bodyCellMassIndex, 0):
            return ("厂家说明将偏低与活性组织占比、肌肉量及基础代谢联系；该模型指标不能独立判断身体机能或免疫力。",
                "厂家一般成人建议：\n1. 原文提到优质蛋白1.2–1.6g/kg体重，仅作原文对照，不直接作为个人摄入目标。\n2. 原文建议每周3–4次抗阻训练，须结合个人体能安排。\n3. 规律饮水，限水者遵专业意见。\n4. 合理搭配蔬菜、水果。")
        default: return nil
        }
    }
}
