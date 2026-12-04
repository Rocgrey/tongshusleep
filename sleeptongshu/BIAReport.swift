import Foundation
import CryptoKit
import SwiftProtobuf

/// Wire field names and units follow IW_BIAOutput, not the labels in the vendor screenshots.
enum BIAMetric: String, Codable, CaseIterable, Identifiable, Sendable {
    case bodyFatPercentage, muscleMassKg, bodyWaterPercentage, visceralFatLevel, boneMassKg
    case bodyFatKg, bodyWaterKg, proteinKg, bmrKcal, phaseAngleDeg, icwKg, ecwKg
    case fatFreeMassKg, bodyCellMassKg, intracellularMassKg, extracellularMassKg
    case naKRatio, bmi, bodyCellMassIndex, idealWeightKg, impedanceOhm, proteinFactor

    var id: String { rawValue }
    var title: String {
        switch self {
        case .bodyFatPercentage: "体脂肪率"
        case .muscleMassKg: "肌肉量"
        case .bodyWaterPercentage: "身体水分率"
        case .visceralFatLevel: "内脏脂肪等级"
        case .boneMassKg: "骨量"
        case .bodyFatKg: "体脂肪质量"
        case .bodyWaterKg: "身体水分质量"
        case .proteinKg: "蛋白质量"
        case .bmrKcal: "基础代谢率"
        case .phaseAngleDeg: "相位角"
        case .icwKg: "细胞内液质量"
        case .ecwKg: "细胞外液质量"
        case .fatFreeMassKg: "去脂体重"
        case .bodyCellMassKg: "体细胞质量"
        case .intracellularMassKg: "细胞内质量"
        case .extracellularMassKg: "细胞外质量"
        case .naKRatio: "钠钾比值"
        case .bmi: "身体质量指数"
        case .bodyCellMassIndex: "体细胞指数"
        case .idealWeightKg: "理想体重 · 厂商估计"
        case .impedanceOhm: "生物电阻抗"
        case .proteinFactor: "蛋白系数"
        }
    }
    var unit: String {
        switch self {
        case .bodyFatPercentage, .bodyWaterPercentage: "%"
        case .bmrKcal: "kcal/天"
        case .phaseAngleDeg: "°"
        case .impedanceOhm: "Ω"
        case .bmi, .bodyCellMassIndex: "kg/m²"
        case .visceralFatLevel, .naKRatio, .proteinFactor: ""
        default: "kg"
        }
    }
    var symbol: String {
        switch self {
        case .bodyFatPercentage, .bodyFatKg, .visceralFatLevel: "circle.lefthalf.filled"
        case .muscleMassKg, .fatFreeMassKg: "figure.strengthtraining.traditional"
        case .bodyWaterPercentage, .bodyWaterKg, .icwKg, .ecwKg: "drop.fill"
        case .boneMassKg: "figure.stand"
        case .proteinKg, .proteinFactor: "circle.hexagongrid.fill"
        case .bmrKcal: "flame.fill"
        case .phaseAngleDeg, .impedanceOhm: "waveform.path.ecg"
        case .naKRatio: "arrow.left.arrow.right"
        case .bmi, .idealWeightKg: "scalemass.fill"
        default: "circle.dotted.circle.fill"
        }
    }
    var explanation: String {
        switch self {
        case .bodyFatPercentage: "设备对脂肪占身体质量比例的估计。单次结果会受接触状态和水分变化影响。"
        case .muscleMassKg: "设备估计的肌肉质量，单位是 kg，不是百分比；不同厂商的模型不宜直接比较。"
        case .bodyWaterPercentage: "设备估计的身体水分比例，不代表一次饮水后就能精确测出变化。"
        case .visceralFatLevel: "厂商算法给出的等级，并非直接测量脂肪体积；当前资料未提供该固件的分级范围。"
        case .boneMassKg: "算法估计的骨量，不是骨密度，不能据此判断骨骼疾病。"
        case .bodyFatKg: "设备估计的脂肪质量。本页仅记录设备返回值，不设减重或增重目标。"
        case .bodyWaterKg: "算法估计的全身水分质量。不要与细胞内液、外液再次相加。"
        case .proteinKg: "算法估计的蛋白质量，不是化验结果，也不用于决定蛋白摄入量。"
        case .bmrKcal: "厂商估计的基础状态能量消耗，不是每日进食或运动的目标。"
        case .phaseAngleDeg: "与阻抗信号相位相关的设备结果。测量频率和适用人群未提供；图中仅与厂家截图的范围对照，不据此判断身体状态。"
        case .icwKg, .ecwKg: "厂商模型估计的细胞内外液体质量。单次阻抗估计不能用于判断脱水或疾病。"
        case .fatFreeMassKg: "除脂肪以外的身体质量估计，包含水分、骨等，不等于肌肉量。"
        case .bodyCellMassKg, .intracellularMassKg, .extracellularMassKg, .bodyCellMassIndex:
            "厂商体成分模型的派生指标；与水分、肌肉等字段存在重叠，不可把各项相加。"
        case .naKRatio: "厂商通过阻抗模型估计的比值，不是血液钠钾浓度，不能用于判断电解质异常。"
        case .bmi: "设备根据其资料计算的质量指数；本页不根据 BMI 评价体型，生长期也不套用成人分界。"
        case .idealWeightKg: "仅保留厂商原始字段供溯源，不代表适合你的体重或需要达到的目标。"
        case .impedanceOhm: "设备返回的生物电阻抗值。原始实时信号包不能直接替代完整体成分报告。"
        case .proteinFactor: "厂商模型中的蛋白系数；当前资料没有提供完整定义或可用于分级的参考范围。"
        }
    }
    var suggestion: String {
        switch self {
        case .bodyWaterPercentage, .bodyWaterKg, .icwKg, .ecwKg:
            "建议在相近时段和日常状态下复测，记录水分相关变化；不要依据单次结果刻意增减饮水。"
        case .muscleMassKg, .fatFreeMassKg:
            "建议比较同设备、相近条件下的多次结果，不把单次浮动直接解释为肌肉增减。"
        case .boneMassKg:
            "建议仅将此项保留作设备趋势记录；如关注骨骼状况，需要使用适当的专门检查。"
        case .proteinKg, .proteinFactor:
            "建议保持日常规律饮食，不根据此项估计自行增减营养补充剂。"
        case .bmrKcal:
            "建议把它作为设备估计留档，不用它设定饮食限制或代替完整的活动能量评估。"
        case .phaseAngleDeg, .impedanceOhm:
            "建议先检查佩戴和电极接触，在相近条件下复测；不同频率或设备的值不直接比较。"
        case .naKRatio:
            "建议仅作厂商算法记录，不据此调整盐、钾摄入或补充剂；真实浓度需要相应检查。"
        case .idealWeightKg:
            "建议将这个厂商字段仅作溯源保留，不围绕它设定体重目标。"
        case .bmi, .bodyFatPercentage, .bodyFatKg, .visceralFatLevel:
            "建议先核对设备使用的个人资料，观察相近条件下的重复测量，不以单次估计评价体型。"
        default:
            "建议与相同设备的多次结果对照；这些模型指标相互重叠，不相加，也不单凭一项作身体状态判断。"
        }
    }
    func accepts(_ value: Double) -> Bool {
        guard value.isFinite, value >= 0 else { return false }
        if self == .bodyFatPercentage || self == .bodyWaterPercentage { return value <= 100 }
        // These are corruption guards, not normative health ranges. Zero is retained
        // only when explicitly present on the wire; absent fields stay absent.
        return value < 1_000_000
    }
    func value(in output: IW_BIAOutput) -> Double? {
        let pair: (Bool, Float)
        switch self {
        case .bodyFatPercentage: pair = (output.hasBodyFatPercentage, output.bodyFatPercentage)
        case .muscleMassKg: pair = (output.hasMuscleMassKg, output.muscleMassKg)
        case .bodyWaterPercentage: pair = (output.hasBodyWaterPercentage, output.bodyWaterPercentage)
        case .visceralFatLevel: pair = (output.hasVisceralFatLevel, output.visceralFatLevel)
        case .boneMassKg: pair = (output.hasBoneMassKg, output.boneMassKg)
        case .bodyFatKg: pair = (output.hasBodyFatKg, output.bodyFatKg)
        case .bodyWaterKg: pair = (output.hasBodyWaterKg, output.bodyWaterKg)
        case .proteinKg: pair = (output.hasProteinKg, output.proteinKg)
        case .bmrKcal: pair = (output.hasBmrKcal, output.bmrKcal)
        case .phaseAngleDeg: pair = (output.hasPhaseAngleDeg, output.phaseAngleDeg)
        case .icwKg: pair = (output.hasIcwKg, output.icwKg)
        case .ecwKg: pair = (output.hasEcwKg, output.ecwKg)
        case .fatFreeMassKg: pair = (output.hasFatFreeMassKg, output.fatFreeMassKg)
        case .bodyCellMassKg: pair = (output.hasBodyCellMassKg, output.bodyCellMassKg)
        case .intracellularMassKg: pair = (output.hasIntracellularMassKg, output.intracellularMassKg)
        case .extracellularMassKg: pair = (output.hasExtracellularMassKg, output.extracellularMassKg)
        case .naKRatio: pair = (output.hasNaKRatio, output.naKRatio)
        case .bmi: pair = (output.hasBmi, output.bmi)
        case .bodyCellMassIndex: pair = (output.hasBodyCellMassIndex, output.bodyCellMassIndex)
        case .idealWeightKg: pair = (output.hasIdealWeightKg, output.idealWeightKg)
        case .impedanceOhm: pair = (output.hasImpedanceOhm, output.impedanceOhm)
        case .proteinFactor: pair = (output.hasProteinFactor, output.proteinFactor)
        }
        let value = Double(pair.1)
        return pair.0 && accepts(value) ? value : nil
    }
}

struct BIAReport: Codable, Identifiable, Equatable, Sendable {
    var id: String
    var readAt: Date
    var lastReadAt: Date
    var deviceKey: String
    var deviceName: String
    var firmware: String?
    var sequence: UInt32
    var values: [String: Double]
    var payloadBase64: String
    /// The current BIA wire message has no measurement timestamp. Never substitute readAt.
    var measuredAt: Date? = nil

    subscript(_ metric: BIAMetric) -> Double? {
        guard let value = values[metric.rawValue], metric.accepts(value) else { return nil }
        return value
    }
    var availableCount: Int { BIAMetric.allCases.filter { self[$0] != nil }.count }

    static func decode(_ record: WearableProbeRecord, deviceKey: String, name: String, firmware: String?) throws -> Self? {
        guard record.type == 15 else { return nil }
        let wire: IW_HisData
        if let encoded = record.protobufBase64, let bytes = Data(base64Encoded: encoded) {
            wire = try IW_HisData(serializedBytes: bytes, partial: true)
        } else { wire = try IW_HisData(jsonString: record.protobufJSON) }
        guard wire.hasSeq, wire.seq == record.sequence,
              case .thirdPartyDataV2(let third) = wire.data, case .biaoutputData(let output) = third.data else { return nil }
        let values = Dictionary(uniqueKeysWithValues: BIAMetric.allCases.compactMap { metric in
            metric.value(in: output).map { (metric.rawValue, $0) }
        })
        guard !values.isEmpty else { return nil }
        let payload = try output.serializedData(partial: true)
        // Same sequence + same content on the same device is the same undated record.
        // Preserve corrections and sequence reuse with different content as separate records.
        let hash = SHA256.hash(data: Data("\(deviceKey)|\(wire.seq)|".utf8) + payload).map { String(format: "%02x", $0) }.joined()
        return Self(id: hash, readAt: record.receivedAt, lastReadAt: record.receivedAt, deviceKey: deviceKey,
                    deviceName: name, firmware: firmware, sequence: wire.seq, values: values,
                    payloadBase64: (try wire.serializedData(partial: true)).base64EncodedString())
    }
    static func merge(_ incoming: [Self], into existing: [Self]) -> [Self] {
        var result = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for var row in incoming {
            if let old = result[row.id] {
                row.readAt = min(old.readAt, row.readAt)
                row.lastReadAt = max(old.lastReadAt, row.lastReadAt)
            }
            result[row.id] = row
        }
        return Array(result.values.sorted { $0.readAt == $1.readAt ? $0.id < $1.id : $0.readAt > $1.readAt }.prefix(500))
    }
}

/// Real-time status is not a body composition result; it only drives acquisition UI.
struct BIAAcquisition: Equatable {
    var contact: Bool?
    var packets = 0
    var resultAvailable = false
    mutating func receive(type: UInt32, words: [UInt32]) {
        if type == 1024, let first = words.first, first <= 1 { contact = first == 1 }
        if type == 512, let last = words.last {
            packets += 1
            if last == 1 { resultAvailable = true }
        }
    }
}
