import Foundation

/// Literal source text, kept separate from measured values and clinical advice.
enum BIAReferenceCatalog {
    struct Band: Decodable {
        let label: String
        let conclusion: String
        let advice: String
        var resultText: String? { conclusion.isEmpty ? nil : conclusion }
        var adviceText: String? { advice.isEmpty ? nil : advice }
    }
    struct Entry: Decodable {
        let explanation: String
        let generalAdvice: String
        let bands: [Band]
        let sourceNote: String?
        func band(_ label: String) -> Band? { bands.first { $0.label == label } }
    }
    private static let entries: [String: Entry] = {
        guard let url = Bundle.main.url(forResource: "BIAReferenceCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let values = try? JSONDecoder().decode([String: Entry].self, from: data) else { return [:] }
        return values
    }()
    static func entry(_ metric: BIAMetric) -> Entry? { entries[metric.rawValue] }
    static let attribution = "厂家说明 · 科普参考，非诊断"
    static let limitations = "以下为参数表原文的一般性描述，不代表对你的疾病判断或个人处方。设备骨量不等于骨密度，钠钾比不等于血液检测；不要据此自行调整饮水、盐钾或营养补充剂。以设备说明和专业意见为准。"
}
