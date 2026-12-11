import Foundation
import CoreBluetooth
import Combine
import SwiftProtobuf

enum BIAMeasurementState: Equatable {
    case idle, contact, measuring, reading, completed, cancelled, failed
    var isActive: Bool { self == .contact || self == .measuring || self == .reading }
}

enum WearableProbeProtocol {
    static func infoRequest() throws -> WearableFrame {
        var request = IW_DeviceInfoRequest()
        request.reserved = 123
        request.operation = .read
        return WearableFrame(opcode: 0, payload: try request.serializedData())
    }
    static func realtimeRequest(battery: Bool) throws -> WearableFrame {
        var request = IW_RtSubscriber()
        if battery { request.battery = .onlyOnce } else { request.health = .onlyOnce }
        return WearableFrame(opcode: 0x70, payload: try request.serializedData())
    }
    static func timeRequest() throws -> WearableFrame {
        var request = IW_RtSubscriber(); request.time = .onlyOnce
        return WearableFrame(opcode: 0x70, payload: try request.serializedData())
    }
    static func sensorRequest(stop: Bool, type: UInt32 = 528) throws -> WearableFrame {
        var request = IW_RtSubscriber()
        request.sensor.operation = stop ? .sensorStopSync : .sensorStartSync
        request.sensor.type = type
        return WearableFrame(opcode: 0x70, payload: try request.serializedData())
    }

    /// Directory time, not sequence magnitude, orders history after the device's ring
    /// buffer wraps. Adjacent transport chunks overlap
    /// one endpoint so both observed exclusive-end firmware and older firmware can respond.
    /// Received packets are deduplicated by type/sequence; the final boundary stays explicit.
    static func sampleRanges(_ indexes: [IW_HisIndex], limit: UInt32, chunk: UInt32 = 240) -> [ClosedRange<UInt32>] {
        guard limit > 0, chunk > 1 else { return [] }
        let ordered = indexes.enumerated().filter { $0.element.startSeq <= $0.element.endSeq }.sorted { a, b in
            let x = a.element, y = b.element
            let tx = x.hasTime && x.time.hasSeconds && x.time.seconds >= 946684800 ? x.time.seconds : nil
            let ty = y.hasTime && y.time.hasSeconds && y.time.seconds >= 946684800 ? y.time.seconds : nil
            if tx != ty { return (tx ?? 0) > (ty ?? 0) }
            if x.endSeq != y.endSeq { return x.endSeq > y.endSeq }
            return a.offset < b.offset
        }.map(\.element)
        var remaining = UInt64(limit)
        var covered: [ClosedRange<UInt64>] = []
        var result: [ClosedRange<UInt32>] = []
        for index in ordered {
            guard remaining > 0 else { break }
            // Subtract intervals already requested. A single numeric ceiling would
            // discard older high-sequence blocks after a newer low-sequence block.
            var fragments = [UInt64(index.startSeq)...UInt64(index.endSeq)]
            for previous in covered {
                fragments = fragments.flatMap { range -> [ClosedRange<UInt64>] in
                    guard range.overlaps(previous) else { return [range] }
                    var parts: [ClosedRange<UInt64>] = []
                    if range.lowerBound < previous.lowerBound { parts.append(range.lowerBound...(previous.lowerBound - 1)) }
                    if previous.upperBound < range.upperBound { parts.append((previous.upperBound + 1)...range.upperBound) }
                    return parts
                }
            }
            for range in fragments.reversed() where remaining > 0 {
                let high = range.upperBound
                let take = min(remaining, high - range.lowerBound + 1), start = high - (take - 1)
                var cursor = start
                while cursor <= high {
                    let end = min(high, cursor + UInt64(chunk) - 1)
                    result.append(UInt32(cursor)...UInt32(end))
                    if end == high { break }
                    cursor = end
                }
                covered.append(start...high)
                remaining -= take
            }
        }
        return result
    }
    static func historyRequest(type: Int, range: ClosedRange<UInt32>? = nil, stop: Bool = false) throws -> WearableFrame {
        guard let type = IW_HisDataType(rawValue: type) else { throw VeepooImportError.malformed }
        var request = IW_HisSubscriber()
        if stop {
            request.operation = .stopSync
            var value = IW_HisStopSync(); value.type = type
            request.stopSync = value
        } else if let range {
            request.operation = .startSync
            var block = IW_HisBlock(); block.startSeq = range.lowerBound; block.endSeq = range.upperBound
            var value = IW_HisStartSync(); value.type = type; value.block = [block]
            request.startSync = value
        } else {
            request.operation = .itSync
            var value = IW_HisITSync(); value.type = type
            request.itSync = value
        }
        return WearableFrame(opcode: 0x80, payload: try request.serializedData())
    }
    static func sampleRange(_ indexes: [IW_HisIndex], limit: UInt32) -> ClosedRange<UInt32>? {
        guard limit > 0, let index = indexes.filter({ $0.startSeq <= $0.endSeq }).max(by: { $0.endSeq < $1.endSeq }) else { return nil }
        let offset = min(index.endSeq - index.startSeq, limit - 1)
        return (index.endSeq - offset)...index.endSeq
    }

    static func record(_ value: IW_HisData, type: Int, receivedAt: Date = .now) throws -> WearableProbeRecord {
        var record = WearableProbeRecord(type: type, sequence: value.seq, receivedAt: receivedAt, protobufJSON: try value.jsonString())
        record.protobufBase64 = try value.serializedData(partial: type == 15).base64EncodedString()
        if case .health(let health) = value.data {
            if health.hasHrData, VitalKind.heart.accepts(Double(health.hrData.avgBpm)) { record.heartRate = Double(health.hrData.avgBpm) }
            if health.hasBxoyData, VitalKind.oxygen.accepts(Double(health.bxoyData.agvOxy)) { record.oxygen = Double(health.bxoyData.agvOxy) }
            if health.hasPedoData { record.steps = health.pedoData.step }
        }
        return record
    }
}

@MainActor
final class WearableProbeClient: ObservableObject {
    @Published private(set) var report: WearableProbeReport?
    @Published private(set) var reportURL: URL?
    @Published private(set) var isBusy = false
    @Published private(set) var status = "等待连接设备"
    @Published private(set) var battery: DeviceBatteryReading?
    @Published private(set) var history: WearableDecodedHistory?
    @Published private(set) var savedVitalsMessage: String?
    @Published private(set) var biaState = BIAMeasurementState.idle
    @Published private(set) var biaStatus = "准备好后，主动开始一次测量"
    @Published private(set) var biaAcquisition = BIAAcquisition()
    @Published private(set) var biaSecondsRemaining = 35
    @Published private(set) var biaDeviceConnected = false
    @Published private(set) var biaMeasurementPending = false
    private var pendingBIAOwner: String?
    var biaScope: (() -> String?)?
    var onBIAReports: (([BIAReport], String) -> Void)?
    private var biaTask: Task<Void, Never>?
    private var biaGeneration = UUID()
    private var biaOwner: String?
    private var biaHistory = false
    private var biaRows: [BIAReport] = []
    private var biaSignal = BIAAcquisition()
    private var biaSignalPublishedAt = Date.distantPast
    var onRealtimeVitals: (([(VitalKind, Double)]) -> Void)?
    var rawUploadScope: (() -> String?)?
    private var task: Task<Void, Never>?
    private var decoder = WearableFrameDecoder()
    private weak var peripheral: CBPeripheral?
    private var writer: CBCharacteristic?
    private var awaitingWrite = false
    private var writeError: String?
    private var answers: Set<String> = []
    private var indexes: [Int: [IW_HisIndex]] = [:]
    private var received: [Int: Set<UInt32>] = [:]
    private var failedTypes: Set<Int> = []
    private var activeType: Int?
    private var activeRange: ClosedRange<UInt32>?
    private var storedBytes = 0
    private var generation = UUID()
    private var lastHistoryAt: Date?
    private var rawCaptureActive = false
    private var rawWords = 0
    private var rawPacketKeys: Set<String> = []
    private var rawSensorType: UInt32 = 528
    private var rawTypeCounts: [UInt32: Int] = [:]
    private var pendingRecords: [WearableProbeRecord] = []
    private var pendingPackets: [RawSensorPacket] = []
    private var publishTask: Task<Void, Never>?

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing") {
            if ProcessInfo.processInfo.arguments.contains("-ui-testing-probe") {
                var fixture = WearableProbeReport(deviceName: "BPH6-6886 · 界面测试示例", deviceKey: "ui-fixture",
                                                   userReportedFirmware: "78.1.0.41 · 算法 1.11.2")
                fixture.finishedAt = .now
                if ProcessInfo.processInfo.arguments.contains("-ui-testing-probe-incomplete") { fixture.finishedAt = nil }
                fixture.currentSteps = 4312
                fixture.observedFirmware = "78.1.0.41"
                fixture.channels[0].received = 3; fixture.channels[0].state = "本段读取完成"
                fixture.channels[3].state = "查询未响应，尚不能确认支持情况"
                fixture.records = [62.0, 65, 63].enumerated().map {
                    WearableProbeRecord(type: 0, sequence: UInt32($0.offset), receivedAt: .now, protobufJSON: "{}", heartRate: $0.element)
                }
                fixture.note = "这些是界面测试示例，不是实际设备读取结果。"
                if ProcessInfo.processInfo.arguments.contains("-ui-testing-bio") {
                    fixture.deviceName = "BIO · 界面测试示例"; fixture.observedModel = "BIO9"
                    fixture.deviceKey = "ui-bio-fixture"; fixture.userReportedFirmware = "103.0.0.11 · 测试"
                    fixture.observedFirmware = "103.0.0.11"; fixture.batteryRaw = 100; fixture.batteryIsPercentage = true
                    fixture.records = (0..<6).compactMap { index in
                        var value = IW_HisData(); value.seq = UInt32(index)
                        var health = IW_HisDataHealth()
                        let nightTime = StepDates.calendar.date(bySettingHour: 6, minute: 0, second: 0, of: .now)!
                        let daytime = StepDates.calendar.date(bySettingHour: 14, minute: 0, second: 0, of: StepDates.calendar.date(byAdding: .day, value: -1, to: .now)!)!
                        let date = ProcessInfo.processInfo.arguments.contains("-ui-testing-bio-night") ? nightTime : daytime
                        health.timeStamp.dateTime.seconds = UInt32(date.timeIntervalSince1970 + 28800 - Double(6 - index) * 600)
                        health.timeStamp.timeZone = 80
                        if ProcessInfo.processInfo.arguments.contains("-ui-testing-bio-night") {
                            health.sleepData.sleepData = [1,2,3,4,5]; health.sleepData.shutDown = false; health.sleepData.charge = false
                        }
                        health.hrData.minBpm = 60; health.hrData.maxBpm = 80; health.hrData.avgBpm = UInt32(64 + index)
                        health.bxoyData.minOxy = 98; health.bxoyData.maxOxy = 98; health.bxoyData.agvOxy = 98
                        health.bpData.sbp = 110; health.bpData.dbp = 70
                        health.hrvData.sdnn = 420; health.hrvData.rmssd = 350; health.hrvData.pnn50 = 100
                        health.hrvData.mean = 8000; health.hrvData.fatigue = 70
                        value.health = health
                        return try? WearableProbeProtocol.record(value, type: 0)
                    }
                    fixture.channels[0].received = fixture.records.count
                    if ProcessInfo.processInfo.arguments.contains("-ui-testing-raw-sensors") {
                        fixture.rawSensorPackets = [UInt32(16), 512].compactMap { type in
                            var notification = IW_RtNotification()
                            notification.rtSensordata.type = type
                            notification.rtSensordata.time.seconds = 1794390000
                            notification.rtSensordata.seq = 37
                            notification.rtSensordata.data = type == 16 ? [100, UInt32(bitPattern: -1012), 202, 102, UInt32(bitPattern: -1010), 204] : [105, 140, 900, 1400, 300, 105]
                            guard let bytes = try? notification.serializedData() else { return nil }
                            return try? RawSensorPacket(notification.rtSensordata, notification: bytes)
                        }
                        fixture.rawSensorStatus = "原始信号界面测试示例 · 非真实采集"
                    }
                    battery = DeviceBatteryReading(level: 100, isPercentage: true)
                    history = WearableHistoryDecoder.decode(fixture)
                }
                report = fixture; battery = DeviceBatteryReading(gridLevel: 7, maximum: 9)
                if fixture.batteryIsPercentage == true { battery = DeviceBatteryReading(level: 100, isPercentage: true) }
                status = "界面测试示例 · 非真实设备数据"
            }
            return
        }
        #endif
        let session = generation
        Task { [weak self] in
            let restored = await WearableProbeWorker.shared.restore()
            guard let self, self.generation == session, self.report == nil,
                  let (report, url, history) = restored else { return }
            self.report = report; self.reportURL = url; self.history = history
            if let finished = report.finishedAt {
                if let raw = report.batteryRaw ?? report.batteryLevel0To9 {
                    self.battery = WearableHistoryDecoder.battery(raw, model: report.observedModel, firmware: report.observedFirmware, at: finished)
                }
            }
        }
    }

    func prepare(name: String, id: UUID, services: [String], characteristics: [String: [String]]) {
        cancel()
        resetBIAStatus()
        generation = UUID()
        decoder = WearableFrameDecoder(); answers = []; indexes = [:]; received = [:]; failedTypes = []
        activeType = nil; activeRange = nil; storedBytes = 0; battery = nil; reportURL = nil
        rawCaptureActive = false; rawWords = 0; rawPacketKeys = []; rawTypeCounts = [:]
        history = nil; savedVitalsMessage = nil; lastHistoryAt = nil
        report = WearableProbeReport(deviceName: name, deviceKey: WearableVital.deviceKey(id.uuidString),
                                     userReportedFirmware: WearableGatt.reportedFirmware(for: name),
                                     services: services, characteristics: characteristics)
        status = "已识别数据通道 · 正在开启接收"
        checkpoint()
    }

    func start(peripheral: CBPeripheral, writer: CBCharacteristic) {
        guard !isBusy, report?.finishedAt == nil else { return }
        self.peripheral = peripheral; self.writer = writer; awaitingWrite = false; writeError = nil
        biaDeviceConnected = peripheral.state == .connected
        isBusy = true
        biaOwner = biaScope?()
        let session = generation
        task = Task { [weak self] in
            guard let self else { return }
            defer { if self.generation == session { self.finish() } }
            do {
                self.status = "正在读取型号与固件"
                _ = try await self.ask(try WearableProbeProtocol.infoRequest(), key: "info")
                self.status = "正在读取电量与当天步数"
                _ = try await self.ask(try WearableProbeProtocol.realtimeRequest(battery: true), key: "battery")
                _ = try await self.ask(try WearableProbeProtocol.realtimeRequest(battery: false), key: "health")
                _ = try await self.ask(try WearableProbeProtocol.timeRequest(), key: "time")
                self.checkpoint()
                if WearableHistoryDecoder.isBIO(model: self.report?.observedModel, firmware: self.report?.observedFirmware) {
                    // Firmware may only honor one bit in a combined mask. Probe channels
                    // separately, with a stop between them; do not start diagnostic modes.
                    for type in RawCapturePolicy.types {
                        try Task.checkCancellation()
                        self.rawSensorType = type
                        self.report?.rawSensorAttempts = (self.report?.rawSensorAttempts ?? []) + [type]
                        self.status = "自动采集原始信号 · 类型 \(type)"
                        self.rawCaptureActive = true
                        self.report?.rawSensorStatus = "正在逐类采集原始信号，约 20 秒；不计算睡眠阶段"
                        do {
                            try await self.send(try WearableProbeProtocol.sensorRequest(stop: false, type: type))
                            try await Task.sleep(for: .seconds(5))
                            try await self.send(try WearableProbeProtocol.sensorRequest(stop: true, type: type))
                        } catch is CancellationError {
                            guard self.generation == session else { return }
                            self.stopRawCapture(); throw CancellationError()
                        } catch {
                            guard self.generation == session else { return }
                            self.stopRawCapture()
                            self.event("原始类型 \(type) 请求中断：\(error.localizedDescription)")
                        }
                        self.rawCaptureActive = false
                    }
                    self.flushPackets()
                    let count = self.report?.rawSensorPackets?.count ?? 0
                    self.report?.rawSensorStatus = count == 0 ? "自动采集已结束，未收到原始包；不代表设备不支持" : "自动采集结束，保留 \(count) 个原始包；未返回的类型不补造"
                    self.report?.rawSensorFinishedAt = .now
                    self.checkpoint()
                }
                for type in self.report?.channels.map(\.type) ?? [] {
                    try Task.checkCancellation()
                    if type == 15 && !WearableHistoryDecoder.isBIO(model: self.report?.observedModel, firmware: self.report?.observedFirmware) {
                        self.channel(type, state: "仅对已确认协议的 BIO 查询")
                        continue
                    }
                    self.activeType = type; self.activeRange = nil
                    let name = self.report?.channels.first { $0.type == type }?.name ?? "历史数据"
                    self.status = "正在检查\(name)"
                    self.channel(type, state: "正在查询")
                    let replied = try await self.ask(try WearableProbeProtocol.historyRequest(type: type), key: "index-\(type)")
                    guard !self.failedTypes.contains(type) else { continue }
                    guard replied else { self.channel(type, state: "查询未响应，尚不能确认支持情况"); continue }
                    let table = self.indexes[type] ?? []
                    let ranges = WearableProbeProtocol.sampleRanges(table, limit: type == 4 ? 288 : type == 0 ? 2880 : 8,
                                                                   chunk: type == 4 ? 288 : 240)
                    guard !ranges.isEmpty else {
                        self.channel(type, state: table.isEmpty ? "设备返回空目录" : "目录范围无法识别"); continue
                    }
                    if let index = self.report?.channels.firstIndex(where: { $0.type == type }) {
                        self.report?.channels[index].requestedStart = ranges.map(\.lowerBound).min()
                        self.report?.channels[index].requestedEnd = ranges.map(\.upperBound).max()
                        self.report?.channels[index].requestedRanges = []
                    }
                    var allComplete = true
                    for (part, range) in ranges.enumerated() {
                        try Task.checkCancellation()
                        guard !self.failedTypes.contains(type), self.storedBytes < 8_000_000,
                              (self.report?.records.count ?? 0) < 4096 else { allComplete = false; break }
                        if let index = self.report?.channels.firstIndex(where: { $0.type == type }) {
                            self.report?.channels[index].requestedRanges?.append(.init(start: range.lowerBound, end: range.upperBound))
                        }
                        self.channel(type, state: "正在读取第 \(part + 1)/\(ranges.count) 段")
                        let complete = try await self.capture(type: type, range: range)
                        if !complete { allComplete = false }
                    }
                    if !self.failedTypes.contains(type) {
                        let count = self.received[type]?.count ?? 0
                        self.channel(type, state: allComplete ? "本次请求区间读取完成" : count > 0 ? "已收到部分记录，未确认完整覆盖" : "未收到记录，等待已结束")
                    }
                    self.checkpoint()
                }
                self.activeType = nil; self.activeRange = nil
                self.status = "本次验证完成 · 已收到 \(self.report?.records.count ?? 0) 条历史记录"
            } catch is CancellationError {
                guard self.generation == session else { return }
                self.status = "验证已结束，已收到的记录已保留"
            } catch {
                guard self.generation == session else { return }
                self.status = "读取中断：\(error.localizedDescription)"
                self.event(self.status)
            }
        }
    }

    func fail(_ message: String) { event(message); cancel(); status = message }

    func cancel() {
        cancelBIA()
        stopRawCapture()
        task?.cancel(); task = nil
        if isBusy || (report != nil && report?.finishedAt == nil) {
            for index in report?.channels.indices ?? 0..<0 where report?.channels[index].state.hasPrefix("正在") == true {
                report?.channels[index].state = "读取中断，已收到的记录已保留"
            }
            if isBusy { status = "验证已结束，已收到的记录已保留" }
            finish()
        }
        generation = UUID()
        peripheral = nil; writer = nil; awaitingWrite = false
        biaDeviceConnected = false
    }

    private func finish() {
        flushPackets()
        stopRawCapture()
        for index in report?.channels.indices ?? 0..<0 where report?.channels[index].state.hasPrefix("正在") == true {
            report?.channels[index].state = "读取已结束，本项未完成"
        }
        report?.finishedAt = .now
        report?.rejectedFrames = decoder.rejected
        isBusy = false
        if let report {
            let capture = RawSensorBatchRequest.captureID(report)
            Task { [weak self] in
                let decoded = await WearableProbeWorker.shared.decode(report)
                guard let self, let current = self.report,
                      RawSensorBatchRequest.captureID(current) == capture else { return }
                self.history = decoded
            }
        }
        checkpoint()
        if biaMeasurementPending {
            let owner = pendingBIAOwner
            biaMeasurementPending = false; pendingBIAOwner = nil
            if owner != nil, biaScope?() == owner, canMeasureBIA { startBIA() }
            else { biaStatus = "连接或账号已变化，请重新确认测量。" }
        }
    }

    func didSaveHistory(count: Int?, total: Int, error: String? = nil) {
        if let error { savedVitalsMessage = "体征保存未完成：\(error)" }
        else { savedVitalsMessage = "本次取得 \(total) 条有效体征，新增或更新 \(count ?? 0) 条；重复记录不会累加。" }
    }

    private func checkpoint() {
        flushPackets()
        guard let report else { return }
        let scope = rawUploadScope?()
        let session = generation
        Task { [weak self] in
            do {
                let url = try await WearableProbeWorker.shared.save(report, scope: scope)
                guard let self, self.generation == session else { return }
                self.reportURL = url
            } catch {
                guard let self, self.generation == session else { return }
                self.status = "报告未能保存：\(error.localizedDescription)"
            }
        }
    }

    /// Preserve every accepted packet; publish a single snapshot at most four times
    /// a second so BLE bursts do not rebuild charts or copy growing arrays per packet.
    private func schedulePublish() {
        guard publishTask == nil else { return }
        publishTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            self?.flushPackets()
        }
    }

    private func flushPackets() {
        publishTask?.cancel(); publishTask = nil
        guard !pendingRecords.isEmpty || !pendingPackets.isEmpty, var next = report else { return }
        next.records.append(contentsOf: pendingRecords)
        if !pendingPackets.isEmpty {
            if next.rawSensorPackets == nil { next.rawSensorPackets = [] }
            next.rawSensorPackets?.append(contentsOf: pendingPackets)
        }
        for index in next.channels.indices {
            if let count = received[next.channels[index].type]?.count { next.channels[index].received = count }
        }
        pendingRecords.removeAll(keepingCapacity: true); pendingPackets.removeAll(keepingCapacity: true)
        report = next
    }
    private func stopRawCapture() {
        guard rawCaptureActive else { return }
        rawCaptureActive = false
        report?.rawSensorStatus = "采集已中断，已收到的原始包保留；停止指令尽力发送"
        // Cancellation cannot await send(); this small stop frame fits one BLE write.
        if let peripheral, let writer, peripheral.state == .connected,
           let frame = try? WearableProbeProtocol.sensorRequest(stop: true, type: rawSensorType) {
            let mode: CBCharacteristicWriteType = writer.properties.contains(.write) ? .withResponse : .withoutResponse
            if frame.encoded().count <= peripheral.maximumWriteValueLength(for: mode), mode == .withResponse || peripheral.canSendWriteWithoutResponse {
                peripheral.writeValue(frame.encoded(), for: writer, type: mode)
            }
        }
    }
    private func receiveRawSensor(_ sensor: IW_RtSensorData, notification: Data) throws {
        guard rawCaptureActive else { return }
        let packet = try RawSensorPacket(sensor, notification: notification)
        guard (rawTypeCounts[packet.sensorType] ?? 0) < RawCapturePolicy.maxPacketsPerType,
              (report?.rawSensorPackets?.count ?? 0) + pendingPackets.count < 1024,
              rawWords + packet.sensorDataList.count <= 100000 else { return }
        guard rawPacketKeys.insert(packet.packetKey).inserted else { return }
        pendingPackets.append(packet); rawWords += packet.sensorDataList.count
        rawTypeCounts[packet.sensorType, default: 0] += 1
        schedulePublish()
    }

    private func channel(_ type: Int, state: String) {
        if let index = report?.channels.firstIndex(where: { $0.type == type }) { report?.channels[index].state = state }
    }
    private func event(_ value: String) { if (report?.events.count ?? 0) < 120 { report?.events.append(value) } }
    private func hasAll(type: Int, range: ClosedRange<UInt32>) -> Bool {
        let count = received[type]?.filter { range.contains($0) }.count ?? 0
        return UInt64(count) == UInt64(range.upperBound) - UInt64(range.lowerBound) + 1
    }

    private func capture(type: Int, range: ClosedRange<UInt32>) async throws -> Bool {
        activeRange = range; lastHistoryAt = nil
        try await send(try WearableProbeProtocol.historyRequest(type: type, range: range))
        let deadline = Date.now.addingTimeInterval(type == 4 ? 30 : 12)
        while Date.now < deadline {
            try Task.checkCancellation()
            if failedTypes.contains(type) || hasAll(type: type, range: range) || (!biaHistory && storedBytes >= 8_000_000) { break }
            if let lastHistoryAt, Date.now.timeIntervalSince(lastHistoryAt) > 2 { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        try await send(try WearableProbeProtocol.historyRequest(type: type, stop: true))
        try await Task.sleep(for: .milliseconds(150))
        decoder.discardIncomplete()
        return hasAll(type: type, range: range)
    }

    private func ask(_ frame: WearableFrame, key: String) async throws -> Bool {
        answers.remove(key)
        try await send(frame)
        let deadline = Date.now.addingTimeInterval(4)
        while Date.now < deadline {
            try Task.checkCancellation()
            if answers.contains(key) { return true }
            try await Task.sleep(for: .milliseconds(80))
        }
        event("\(key)：等待响应超时")
        decoder.discardIncomplete()
        return false
    }

    private func send(_ frame: WearableFrame) async throws {
        try Task.checkCancellation()
        guard let peripheral, let writer, peripheral.state == .connected else { throw VeepooImportError.failure("设备已断开") }
        let mode: CBCharacteristicWriteType = writer.properties.contains(.write) ? .withResponse : .withoutResponse
        let size = max(1, peripheral.maximumWriteValueLength(for: mode))
        let bytes = frame.encoded()
        for start in stride(from: 0, to: bytes.count, by: size) {
            let deadline = Date.now.addingTimeInterval(3)
            while mode == .withoutResponse && !peripheral.canSendWriteWithoutResponse {
                try Task.checkCancellation()
                guard Date.now < deadline else { throw VeepooImportError.failure("蓝牙发送繁忙") }
                try await Task.sleep(for: .milliseconds(20))
            }
            writeError = nil; awaitingWrite = mode == .withResponse
            peripheral.writeValue(Data(bytes[start..<min(start + size, bytes.count)]), for: writer, type: mode)
            while awaitingWrite {
                try Task.checkCancellation()
                guard Date.now < deadline else { throw VeepooImportError.failure("蓝牙读取请求未送达") }
                try await Task.sleep(for: .milliseconds(20))
            }
            if let writeError { throw VeepooImportError.failure(writeError) }
        }
    }

    func didWrite(error: Error?) { writeError = error?.localizedDescription; awaitingWrite = false }
    var isConnected: Bool { peripheral?.state == .connected }
    var sessionID: UUID { generation }

    var canMeasureBIA: Bool {
        biaDeviceConnected && isConnected && !isBusy && WearableHistoryDecoder.isBIO(model: report?.observedModel, firmware: report?.observedFirmware)
    }

    var canQueueBIA: Bool {
        biaDeviceConnected && isConnected && isBusy && task != nil && !biaState.isActive &&
            WearableHistoryDecoder.isBIO(model: report?.observedModel, firmware: report?.observedFirmware)
    }

    func requestBIAAfterSync() {
        guard let owner = biaScope?() else { return }
        if canMeasureBIA { startBIA(); return }
        guard canQueueBIA else { biaStatus = "请先连接 BIO 手环。"; return }
        pendingBIAOwner = owner; biaMeasurementPending = true
        biaStatus = "同步结束后开始测量，请保持电极接触。可随时取消。"
    }

    func resetBIAStatus() {
        cancelBIA()
        biaState = .idle; biaStatus = "准备好后，主动开始一次测量"
        biaAcquisition = BIAAcquisition(); biaSecondsRemaining = 35
        biaRows = []; biaOwner = nil
    }

    /// Shares the existing authenticated BLE transport; never overlaps a history sync.
    /// The manufacturer's demo measures for 35 seconds, stops, then syncs history V2.
    func startBIA(historyOnly: Bool = false) {
        guard canMeasureBIA, let owner = biaScope?() else {
            biaStatus = "请连接 BIO，等待读取结束并确认已登录后再试。"; return
        }
        let session = generation, measurement = UUID()
        biaGeneration = measurement; biaOwner = owner; biaRows = []; biaHistory = false
        biaSignal = BIAAcquisition(); biaAcquisition = biaSignal; biaSecondsRemaining = 35
        isBusy = true; biaState = historyOnly ? .reading : .contact
        biaTask = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.generation == session, self.biaGeneration == measurement {
                    self.isBusy = false; self.biaHistory = false
                    self.activeType = nil; self.activeRange = nil; self.biaTask = nil
                }
            }
            do {
                if !historyOnly {
                    self.biaStatus = "正在检查电极接触"
                    try await self.send(try WearableProbeProtocol.sensorRequest(stop: false, type: 1024))
                    try await Task.sleep(for: .seconds(3))
                    try await self.send(try WearableProbeProtocol.sensorRequest(stop: true, type: 1024))
                    self.biaState = .measuring; self.biaStatus = "手指轻触两侧电极，双手不要相碰，保持安静"
                    try await self.send(try WearableProbeProtocol.sensorRequest(stop: false, type: 512))
                    let deadline = Date.now.addingTimeInterval(35)
                    while Date.now < deadline && !self.biaSignal.resultAvailable {
                        try Task.checkCancellation()
                        guard self.biaScope?() == owner else { throw CancellationError() }
                        self.biaSecondsRemaining = max(0, Int(ceil(deadline.timeIntervalSinceNow)))
                        try await Task.sleep(for: .milliseconds(200))
                    }
                    try await self.send(try WearableProbeProtocol.sensorRequest(stop: true, type: 512))
                    try await Task.sleep(for: .milliseconds(500))
                }
                try Task.checkCancellation()
                guard self.generation == session, self.biaScope?() == owner else { throw CancellationError() }
                self.biaState = .reading; self.biaHistory = true
                self.biaStatus = "正在读取设备中的体成分结果"
                self.activeType = 15; self.activeRange = nil
                self.received[15] = []; self.indexes[15] = []; self.failedTypes.remove(15)
                let replied = try await self.ask(try WearableProbeProtocol.historyRequest(type: 15), key: "index-15")
                if replied && !self.failedTypes.contains(15) {
                    let ranges = WearableProbeProtocol.sampleRanges(self.indexes[15] ?? [], limit: 64)
                    for range in ranges {
                        try Task.checkCancellation()
                        _ = try await self.capture(type: 15, range: range)
                        if self.failedTypes.contains(15) { break }
                    }
                }
                guard self.generation == session, self.biaGeneration == measurement,
                      self.biaScope?() == owner else { throw CancellationError() }
                self.biaAcquisition = self.biaSignal
                if !self.biaRows.isEmpty {
                    self.onBIAReports?(self.biaRows, owner)
                    self.biaState = .completed
                    self.biaStatus = "已读取 \(self.biaRows.count) 份设备结果；重复记录会合并。请核对测量时间，历史报告不等于本次新结果。"
                } else {
                    self.biaState = .failed
                    self.biaStatus = self.failedTypes.contains(15) ? "设备未接受体成分历史读取，请核对固件支持。" :
                        "未收到完整体成分结果。已收到的原始信号不会换算成报告；请检查电极接触后重试。"
                }
            } catch {
                guard self.generation == session, self.biaGeneration == measurement else { return }
                self.stopBIACommands()
                self.biaState = error is CancellationError ? .cancelled : .failed
                self.biaStatus = error is CancellationError ? "测量已停止" : "测量中断：\(error.localizedDescription)"
            }
        }
    }

    func cancelBIA() {
        if biaMeasurementPending {
            biaMeasurementPending = false; pendingBIAOwner = nil; biaStatus = "已取消等待测量"
        }
        guard biaState.isActive else { return }
        biaGeneration = UUID(); biaTask?.cancel(); biaTask = nil
        stopBIACommands()
        biaState = .cancelled; biaStatus = "测量已停止，未生成新的报告"
        biaHistory = false; isBusy = false; activeType = nil; activeRange = nil
    }

    private func stopBIACommands() {
        guard let peripheral, let writer, peripheral.state == .connected else { return }
        let mode: CBCharacteristicWriteType = writer.properties.contains(.write) ? .withResponse : .withoutResponse
        // Cancellation/disconnection cannot await the ordinary send loop. Stop both
        // possible sensor modes and the bounded V2 history read on a best-effort basis.
        let frames = [try? WearableProbeProtocol.sensorRequest(stop: true, type: 512),
                      try? WearableProbeProtocol.sensorRequest(stop: true, type: 1024),
                      try? WearableProbeProtocol.historyRequest(type: 15, stop: true)].compactMap { $0 }
        for frame in frames where frame.encoded().count <= peripheral.maximumWriteValueLength(for: mode) {
            if mode == .withoutResponse && !peripheral.canSendWriteWithoutResponse { break }
            peripheral.writeValue(frame.encoded(), for: writer, type: mode)
        }
        awaitingWrite = false
    }

    func receive(_ data: Data) {
        guard isBusy else { return }
        for frame in decoder.append(data) {
            do {
                switch frame.opcode {
                case 0:
                    let value = try IW_DeviceInfoResponse(serializedBytes: frame.payload)
                    report?.observedModel = value.hasModel ? value.model : nil
                    report?.observedFirmware = value.hasVersion ? value.version : nil
                    report?.observedAlgorithm = value.hasBpVersion ? value.bpVersion : nil
                    if value.hasMac, value.mac.count == 6 {
                        report?.algorithmDeviceID = value.mac.map { String(format: "%02X", $0) }.joined()
                    }
                    answers.insert("info")
                    if let raw = report?.batteryRaw ?? report?.batteryLevel0To9 {
                        battery = WearableHistoryDecoder.battery(raw, model: report?.observedModel, firmware: report?.observedFirmware)
                    }
                    if value.hasEncryptionStatus { event("设备返回加密状态原值：\(value.encryptionStatus)") }
                case 0x70:
                    let value = try IW_RtNotification(serializedBytes: frame.payload)
                    if case .rtSensordata(let sensor) = value.data {
                        if biaState.isActive {
                            biaSignal.receive(type: sensor.type, words: sensor.data)
                            if Date.now.timeIntervalSince(biaSignalPublishedAt) >= 0.25 || biaSignal.resultAvailable {
                                biaAcquisition = biaSignal; biaSignalPublishedAt = .now
                            }
                        }
                        try receiveRawSensor(sensor, notification: frame.payload)
                        continue
                    }
                    guard case .rtData(let rt) = value.data else { continue }
                    if rt.hasBattery {
                        let raw = rt.battery.level
                        report?.batteryRaw = raw
                        battery = WearableHistoryDecoder.battery(raw, model: report?.observedModel, firmware: report?.observedFirmware)
                        report?.batteryIsPercentage = battery?.isPercentage
                        report?.batteryLevel0To9 = battery?.isPercentage == false ? raw : nil
                        if battery == nil { event("电量原值 \(raw)，当前型号的电量格式尚未确认") }
                        answers.insert("battery")
                    }
                    if rt.hasTime {
                        answers.insert("time")
                        event("设备实时时钟原值：\(rt.time.seconds)，时区：\(rt.hasTimeZone ? String(rt.timeZone) : "未提供")")
                    }
                    if rt.hasHealth {
                        if rt.health.hasSteps {
                            // Publish the pair atomically so observers never date a new total
                            // with the previous read's timestamp (or invent a missing zero).
                            if var next = report {
                                next.currentSteps = rt.health.steps; next.currentStepsReadAt = .now
                                report = next
                            }
                        }
                        answers.insert("health")
                    }
                    if rt.hasHealthresult {
                        let value = rt.healthresult
                        var vitals: [(VitalKind, Double)] = []
                        if value.hasHr, VitalKind.heart.accepts(Double(value.hr)) { vitals.append((.heart, Double(value.hr))) }
                        if value.hasSpo2, VitalKind.oxygen.accepts(Double(value.spo2)) { vitals.append((.oxygen, Double(value.spo2))) }
                        if !vitals.isEmpty { onRealtimeVitals?(vitals) }
                    }
                case 0x80:
                    // The vendor marks all BIA floats required in proto2. Accept partial
                    // BIA messages so unavailable fields stay absent, never default zero.
                    let notification = try IW_HisNotification(serializedBytes: frame.payload, partial: true)
                    guard notification.hasType, notification.type.rawValue == 15 || notification.isInitialized else {
                        throw VeepooImportError.malformed
                    }
                    try receiveHistory(notification)
                default: event("收到未解析的操作码：\(frame.opcode)，\(frame.payload.count) 字节")
                }
            } catch { event("校验通过，但数据格式暂不能解析：\(error.localizedDescription)") }
        }
    }

    private func receiveHistory(_ notification: IW_HisNotification) throws {
        let type = notification.type.rawValue
        if biaHistory, type == 15, activeType == 15 {
            switch notification.data {
            case .indexTable(let table): indexes[15] = Array(table.index.prefix(128)); answers.insert("index-15")
            case .confirm(let value) where value.hasRet && value.hasOperation && !value.ret && value.operation != .stopSync:
                failedTypes.insert(15); answers.insert("index-15")
            case .hisData(let value):
                guard let range = activeRange, range.contains(value.seq) else { return }
                if case .status(let code) = value.data { if code != .statusOk { failedTypes.insert(15) }; return }
                guard value.data != nil, received[15]?.contains(value.seq) != true else { return }
                received[15, default: []].insert(value.seq); lastHistoryAt = .now
                if let report, let row = try BIAReport.decode(WearableProbeProtocol.record(value, type: 15),
                    deviceKey: report.deviceKey, name: report.deviceName, firmware: report.observedFirmware) {
                    biaRows.append(row)
                }
            default: break
            }
            return
        }
        guard activeType == type, let index = report?.channels.firstIndex(where: { $0.type == type }) else { return }
        switch notification.data {
        case .indexTable(let table):
            indexes[type] = Array(table.index.prefix(128))
            report?.channels[index].directoryEntries = indexes[type]?.map {
                WearableProbeIndex(start: $0.startSeq, end: $0.endSeq,
                    deviceSeconds: $0.hasTime && $0.time.hasSeconds ? $0.time.seconds : nil)
            }
            report?.channels[index].available = table.index.reduce(UInt64(0)) {
                $0 + ($1.endSeq >= $1.startSeq ? UInt64($1.endSeq) - UInt64($1.startSeq) + 1 : 0)
            }
            answers.insert("index-\(type)")
        case .confirm(let value) where !value.ret:
            // A stop acknowledgement is unrelated to the next index query.
            guard value.operation != .stopSync else { return }
            failedTypes.insert(type); answers.insert("index-\(type)")
            channel(type, state: "设备拒绝本次请求，需核对权限或支持情况")
        case .hisData(let value):
            guard let range = activeRange, range.contains(value.seq) else { return }
            if case .status(let code) = value.data {
                if code != .statusOk { failedTypes.insert(type); channel(type, state: "设备返回状态 \(code.rawValue)，本项未完成") }
                return
            }
            guard value.data != nil || !value.unknownFields.data.isEmpty, received[type]?.contains(value.seq) != true else { return }
            let record = try WearableProbeProtocol.record(value, type: type)
            let bytes = record.protobufJSON.utf8.count + (record.protobufBase64?.utf8.count ?? 0)
            guard storedBytes + bytes <= 8_000_000, (report?.records.count ?? 0) + pendingRecords.count < 4096 else {
                storedBytes = 8_000_000; event("已达到本次记录上限"); return
            }
            lastHistoryAt = .now
            received[type, default: []].insert(value.seq)
            pendingRecords.append(record); storedBytes += bytes
            if type == 15, let report, let owner = biaOwner, biaScope?() == owner,
               let row = try BIAReport.decode(record, deviceKey: report.deviceKey, name: report.deviceName, firmware: report.observedFirmware) {
                onBIAReports?([row], owner)
            }
            schedulePublish()
        default: break
        }
    }
}
