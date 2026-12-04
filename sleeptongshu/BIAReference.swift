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
        return index == referenceIndex ? "参考范围内" : "参考" + labels[index]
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
        "范围转录自厂家截图 \(screenshot)。适用年龄、性别、固件及算法版本未提供，仅用于对照原 App 示例，不是通用身体状态标准。按页面两位小数对照，分界值归入右侧区间。‘请继续保持’指规律生活与记录习惯，不是要求维持当前体重或体脂数值。"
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
        return index == reference.referenceIndex ? "请继续保持" : reference.status(for: value)!
    }
    func advice(for value: Double?) -> String {
        guard let value, accepts(value) else { return "完成测量并读取报告后查看；不使用零值代替缺失结果。" }
        if let reference, reference.index(for: value) == reference.referenceIndex { return "请继续保持" }
        return suggestion
    }
    var rangeExplanation: String {
        if let reference { return reference.sourceDescription }
        if self == .muscleMassKg || self == .fatFreeMassKg {
            return "厂家截图为百分比，SDK 返回的是 kg，不能直接比较。保留真实质量和同设备趋势，不套用截图百分比范围。"
        }
        return "厂家截图和接口未给出此项可用参考范围，保留真实数值与同设备趋势，不补造高低结论。"
    }
}
