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
        case .idealWeightKg: "理想体重 · 设备估计"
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
        BIAReferenceCatalog.entry(self)?.explanation ?? "参数表未提供名词解释"
    }
    var suggestion: String {
        "暂无可比范围，不作分档建议。"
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
    /// Only set when a supported wire timestamp is present; never substitute readAt.
    var measuredAt: Date? = nil
    /// User-entered context at first import, NOT inputs verified/sent to the device.
    var readingProfile: BIAProfile? = nil
    var decodingVersion: Int? = nil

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
        let decoded = try BIAWireOutput.decode(output)
        let values = decoded.values
        guard !values.isEmpty else { return nil }
        let payload = try output.serializedData(partial: true)
        // Same sequence + same content on the same device is the same undated record.
        // Preserve corrections and sequence reuse with different content as separate records.
        let hash = SHA256.hash(data: Data("\(deviceKey)|\(wire.seq)|".utf8) + payload).map { String(format: "%02x", $0) }.joined()
        var result = Self(id: hash, readAt: record.receivedAt, lastReadAt: record.receivedAt, deviceKey: deviceKey,
                    deviceName: name, firmware: firmware, sequence: wire.seq, values: values,
                    payloadBase64: (try wire.serializedData(partial: true)).base64EncodedString())
        result.measuredAt = decoded.time.flatMap {
            WearableHistoryDecoder.date($0, model: "BIO9", firmware: firmware, now: record.receivedAt)
        }
        result.decodingVersion = 2
        return result
    }

    func correctingProtocolFields() throws -> Self {
        guard decodingVersion != 2, let bytes = Data(base64Encoded: payloadBase64) else { return self }
        let wire = try IW_HisData(serializedBytes: bytes, partial: true)
        let record = try WearableProbeProtocol.record(wire, type: 15, receivedAt: readAt)
        guard let corrected = try Self.decode(record, deviceKey: deviceKey, name: deviceName, firmware: firmware) else { return self }
        var result = self
        result.values = corrected.values
        result.measuredAt = corrected.measuredAt
        result.decodingVersion = 2
        return result
    }
    static func merge(_ incoming: [Self], into existing: [Self]) -> [Self] {
        var result = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for var row in incoming {
            if let old = result[row.id] {
                row.readAt = min(old.readAt, row.readAt)
                row.lastReadAt = max(old.lastReadAt, row.lastReadAt)
                row.readingProfile = old.readingProfile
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
