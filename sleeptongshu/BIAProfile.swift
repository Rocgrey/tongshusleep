import Foundation

/// Account-local measurement context. Never substitutes for a BIA device result.
struct BIAProfile: Codable, Equatable, Sendable {
    let heightCM: Double
    let weightKG: Double
    let sex: HealthReferenceSex
    let age: Int
    let recordedAt: Date

    init?(heightCM: Double, weightKG: Double, sex: HealthReferenceSex, age: Int, recordedAt: Date = .now) {
        guard heightCM.isFinite, weightKG.isFinite, (50...250).contains(heightCM),
              (10...400).contains(weightKG), (1...120).contains(age), sex != .unspecified else { return nil }
        self.heightCM = heightCM; self.weightKG = weightKG
        self.sex = sex; self.age = age; self.recordedAt = recordedAt
    }
    var bmi: Double { weightKG / pow(heightCM / 100, 2) }
    var supportsAdultReference: Bool { age >= 18 }
    enum CodingKeys: String, CodingKey { case heightCM, weightKG, sex, age, recordedAt }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        guard let validated = try Self(heightCM: values.decode(Double.self, forKey: .heightCM),
            weightKG: values.decode(Double.self, forKey: .weightKG), sex: values.decode(HealthReferenceSex.self, forKey: .sex),
            age: values.decode(Int.self, forKey: .age), recordedAt: values.decode(Date.self, forKey: .recordedAt)) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid BIA profile"))
        }
        self = validated
    }
    var summary: String {
        "\(heightCM.formatted(.number.precision(.fractionLength(0...1)))) cm · \(weightKG.formatted(.number.precision(.fractionLength(0...1)))) kg · \(sex == .female ? "女" : "男") · \(age) 岁"
    }
}
