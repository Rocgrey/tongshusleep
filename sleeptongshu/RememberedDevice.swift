import Foundation

enum DevicePresentation {
    enum WearableFamily {
        case bio7349, e910, hk90, hk50, kb06, kb09, other
        var isKB: Bool { self == .kb06 || self == .kb09 }
        var isHKBand: Bool { self == .hk90 || self == .hk50 }
        var title: String {
            switch self {
            case .bio7349: "BIO-7349"
            case .e910: "E910"
            case .hk90: "HK90"
            case .hk50: "HK50"
            case .kb06: "KB06"
            case .kb09: "KB09"
            case .other: "蓝牙设备"
            }
        }
    }
    static func family(_ raw: String?) -> WearableFamily {
        let value = (raw ?? "").lowercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "-", with: "")
        if BIOAutoConnectionPolicy.recognizes(raw ?? "") { return .bio7349 }
        if value.hasPrefix("e910") { return .e910 }
        if value.hasPrefix("hk90") { return .hk90 }
        if let raw, raw.range(of: #"(?i)^\s*HK[-_ ]?50(?![0-9])"#, options: .regularExpression) != nil { return .hk50 }
        if let raw, raw.range(of: #"(?i)^\s*KB[-_ ]?06(?![0-9])"#, options: .regularExpression) != nil { return .kb06 }
        if let raw, raw.range(of: #"(?i)^\s*KB[-_ ]?09(?![0-9])"#, options: .regularExpression) != nil { return .kb09 }
        return .other
    }
    static func bluetoothName(advertised: String?, peripheral: String?, previous: String? = nil, id: UUID) -> String {
        for candidate in [advertised, peripheral, previous] {
            if let name = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty { return name }
        }
        return "未命名蓝牙设备 · \(id.uuidString.prefix(4))"
    }

    static func name(_ raw: String) -> String {
        let lower = raw.lowercased().replacingOccurrences(of: " ", with: "")
        if ["xiaomi", "小米", "miband", "smartband"].contains(where: lower.contains) { return "设备" }
        if ["gband", "veepoo", "协立"].contains(where: lower.contains) { return "戒指" }
        if ["apple", "苹果"].contains(where: lower.contains) { return "系统健康来源" }
        return raw
    }
}

enum RingDevicePolicy {
    static func recognizes(name: String, services: [String] = []) -> Bool {
        let value = name.lowercased().replacingOccurrences(of: " ", with: "")
        if services.contains(where: { $0.uppercased() == VeepooGatt.service }) { return true }
        return ["ring", "戒指", "l03", "gband", "veepoo", "协立"].contains(where: value.contains)
    }
}

struct RememberedDevice: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var lastConnected: Date
    var verifiedRing: Bool? = nil
    var verifiedWearable: Bool? = nil
    var verifiedConnection: Bool? = nil
}

struct RememberedDeviceStorage {
    let defaults: UserDefaults
    private let key = "rememberedWearablesV1"

    func load() -> [RememberedDevice] {
        guard let data = defaults.data(forKey: key), let records = try? JSONDecoder().decode([RememberedDevice].self, from: data) else { return [] }
        return records.sorted { $0.lastConnected > $1.lastConnected }
    }

    func save(_ records: [RememberedDevice]) {
        if let data = try? JSONEncoder().encode(records) { defaults.set(data, forKey: key) }
    }

    func loadBIOAutoExclusions() -> Set<UUID> {
        Set((defaults.stringArray(forKey: "bioAutoConnectionExclusionsV1") ?? []).compactMap(UUID.init(uuidString:)))
    }

    func saveBIOAutoExclusions(_ ids: Set<UUID>) {
        defaults.set(ids.map(\.uuidString).sorted(), forKey: "bioAutoConnectionExclusionsV1")
    }
}
