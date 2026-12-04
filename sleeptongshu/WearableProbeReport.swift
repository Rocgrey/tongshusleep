import Foundation

struct WearableProbeChannel: Codable, Identifiable {
    var type: Int
    var name: String
    var state = "尚未查询"
    var available: UInt64 = 0
    var received = 0
    var requestedStart: UInt32? = nil
    var requestedEnd: UInt32? = nil
    var requestedRanges: [WearableProbeRange]? = nil
    var directoryEntries: [WearableProbeIndex]? = nil
    var id: Int { type }
}

struct WearableProbeIndex: Codable {
    var start: UInt32
    var end: UInt32
    /// Preserve the wire clock; this is not a UTC instant or a sleep timestamp.
    var deviceSeconds: UInt32?
}

struct WearableProbeRange: Codable {
    var start: UInt32
    var end: UInt32
}

struct WearableProbeRecord: Codable, Identifiable {
    var type: Int
    var sequence: UInt32
    var receivedAt: Date
    var protobufJSON: String
    var protobufBase64: String? = nil
    var heartRate: Double?
    var oxygen: Double?
    var steps: UInt32?
    var id: String { "\(type)-\(sequence)" }
}

struct WearableProbeReport: Codable {
    var schemaVersion = 1
    var startedAt = Date.now
    var finishedAt: Date?
    var deviceName: String
    var deviceKey: String
    var userReportedFirmware: String?
    var observedModel: String?
    var observedFirmware: String?
    var observedAlgorithm: String?
    var batteryLevel0To9: UInt32?
    var batteryRaw: UInt32? = nil
    var batteryIsPercentage: Bool? = nil
    var currentSteps: UInt32?
    var currentStepsReadAt: Date? = nil
    var algorithmDeviceID: String? = nil
    var rawSensorPackets: [RawSensorPacket]? = nil
    var rawSensorStatus: String? = nil
    var rawSensorFinishedAt: Date? = nil
    var rawSensorAttempts: [UInt32]? = nil
    var services: [String] = []
    var characteristics: [String: [String]] = [:]
    var channels: [WearableProbeChannel] = [
        .init(type: 0, name: "健康与睡眠输入"), .init(type: 2, name: "心电"),
        .init(type: 3, name: "光学脉搏波"), .init(type: 4, name: "心跳间隔"),
        .init(type: 6, name: "血氧"), .init(type: 8, name: "温度"),
        .init(type: 15, name: "体成分 BIA"),
        .init(type: 16, name: "转动信号"), .init(type: 17, name: "三轴加速度")
    ]
    var records: [WearableProbeRecord] = []
    var events: [String] = []
    var rejectedFrames = 0
    var note = "本报告有数量和时长限制，不是完整历史备份。健康记录分段读取最近最多 2880 包，心跳间隔最多 288 包，其他通道各 8 包；总计最多 4096 包、8 MB。目录范围不保证覆盖整夜，未返回不代表硬件不支持。有效体征保存在本机，重复读取不累加；分钟步数不能当作当天总步数。睡眠输入不是睡眠分期，原始波形仍需核对编码，不生成自研分期。"
}

enum WearableProbeStorage {
    static var directory: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("wearable-validation", isDirectory: true) }
    static func save(_ report: WearableProbeReport) throws -> URL {
        let directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("probe-\(Int(report.startedAt.timeIntervalSince1970 * 1000))-\(report.deviceKey.prefix(8)).json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(report).write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
        return url
    }
    static func latest() -> (WearableProbeReport, URL)? {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for url in files.filter({ $0.pathExtension == "json" }).sorted(by: { $0.lastPathComponent > $1.lastPathComponent }) {
            if let data = try? Data(contentsOf: url), let report = try? JSONDecoder().decode(WearableProbeReport.self, from: data) { return (report, url) }
        }
        return nil
    }
}

/// Serialize disk work away from the UI, including checkpoints from successive reads.
actor WearableProbeWorker {
    static let shared = WearableProbeWorker()
    var pendingMetadata: [URL: RawPendingUpload] = [:]

    func save(_ report: WearableProbeReport, scope: String? = nil) throws -> URL {
        if let scope {
            _ = try RawSensorPendingStorage.claim(capture: RawSensorBatchRequest.captureID(report), scope: scope)
        }
        let url = try WearableProbeStorage.save(report)
        try RawSensorPendingStorage.save(report)
        try RawSensorPendingStorage.saveHistory(report)
        return url
    }

    func restore() -> (WearableProbeReport, URL, WearableDecodedHistory?)? {
        guard let (report, url) = WearableProbeStorage.latest() else { return nil }
        return (report, url, report.finishedAt == nil ? nil : WearableHistoryDecoder.decode(report))
    }

    func decode(_ report: WearableProbeReport) -> WearableDecodedHistory {
        WearableHistoryDecoder.decode(report)
    }
}
