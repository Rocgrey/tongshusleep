import Foundation
import SwiftProtobuf

/// June 2026 SDK: field 1 is biao_time; the 22 floats occupy fields 2...23.
/// Kept separate from the older generated schema so both firmwares remain readable.
struct BIAWireOutput: SwiftProtobuf.Message, Equatable {
    static let protoMessageName = "SleepGrove.BIAOutput2026"
    var time: IW_DateTime?
    var fields: [Int: Float] = [:]
    var unknownFields = SwiftProtobuf.UnknownStorage()

    init() { }
    mutating func decodeMessage<D: SwiftProtobuf.Decoder>(decoder: inout D) throws {
        while let number = try decoder.nextFieldNumber() {
            switch number {
            case 1: try decoder.decodeSingularMessageField(value: &time)
            case 2...23:
                var value: Float?
                try decoder.decodeSingularFloatField(value: &value)
                if let value { fields[number] = value }
            default: break
            }
        }
    }
    func traverse<V: SwiftProtobuf.Visitor>(visitor: inout V) throws {
        if let time { try visitor.visitSingularMessageField(value: time, fieldNumber: 1) }
        for number in fields.keys.sorted() {
            if let value = fields[number] { try visitor.visitSingularFloatField(value: value, fieldNumber: number) }
        }
        try unknownFields.traverse(visitor: &visitor)
    }
    func isEqualTo(message: any SwiftProtobuf.Message) -> Bool { (message as? Self) == self }

    // Explicit field order from ThirdPartyHealthDataV2.BIAOutput in blesdk260618.aar.
    static let metrics: [BIAMetric] = [
        .bodyFatPercentage, .bodyFatKg, .muscleMassKg, .bodyWaterPercentage, .bodyWaterKg,
        .visceralFatLevel, .boneMassKg, .proteinKg, .bmrKcal, .phaseAngleDeg, .impedanceOhm,
        .icwKg, .ecwKg, .fatFreeMassKg, .bodyCellMassKg, .intracellularMassKg,
        .extracellularMassKg, .naKRatio, .bmi, .bodyCellMassIndex, .proteinFactor, .idealWeightKg
    ]

    static func decode(_ legacy: IW_BIAOutput) throws -> (values: [String: Double], time: IW_DateTime?) {
        let bytes = try legacy.serializedData(partial: true)
        let current = try? Self(serializedBytes: bytes, partial: true)
        if let current, current.time != nil || (!legacy.hasBodyFatPercentage && current.fields[23] != nil) {
            let values = Dictionary(uniqueKeysWithValues: metrics.enumerated().compactMap { index, metric -> (String, Double)? in
                guard let raw = current.fields[index + 2], metric.accepts(Double(raw)) else { return nil }
                return (metric.rawValue, Double(raw))
            })
            return (values, current.time)
        }
        return (Dictionary(uniqueKeysWithValues: BIAMetric.allCases.compactMap { metric in
            metric.value(in: legacy).map { (metric.rawValue, $0) }
        }), nil)
    }
}
