import Foundation
import CoreBluetooth
import Combine
import SwiftData

@MainActor
final class VeepooRingClient: ObservableObject {
    #if SLEEP_VEEPOO
    static let enabled = true
    private var bridge: STVeepooBridge?
    #else
    static let enabled = false
    #endif
    @Published private(set) var isBusy = false
    @Published private(set) var status = "连接戒指后自动同步"
    @Published private(set) var progress: Double?
    @Published private(set) var rejectedCount = 0
    @Published private(set) var events: [String] = []
    @Published private(set) var battery: DeviceBatteryReading?
    @Published private(set) var deviceName: String?
    @Published var validationEnabled = false
    @Published private(set) var syncSummary: String?
    @Published private(set) var syncFailure: String?
    private var ringTask: Task<Void, Never>?
    private var watchdog: Task<Void, Never>?
    private var continuation: CheckedContinuation<VeepooDecodedSleep, Error>?
    private var attempt = UUID()
    private var reading = false
    private var lastDiagnosticWrite = Date.distantPast
    let validation: DeviceValidationStore
    private var validating = false

    init() {
        let testing = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        validation = testing ? DeviceValidationStore(directory: nil) : DeviceValidationStore()
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if testing, arguments.contains("-ui-testing-validation") {
            validation.loadPreview(withSignals: arguments.contains("-validation-signals"))
        }
        if arguments.contains("-ui-testing"), arguments.contains("-ui-testing-battery") {
            deviceName = "L03 Ultra · 界面测试"
            battery = DeviceBatteryReading(level: arguments.contains("-battery-grid") ? 3 : 68,
                                           isPercentage: !arguments.contains("-battery-grid"))
        }
        #endif
    }

    func cancelSync() {
        ringTask?.cancel()
        cancel()
    }

    func syncIfReady(scanner: RingScanner, context: ModelContext, vitals: WearableVitalsStore) {
        guard Self.enabled, scanner.veepooChannelDetected, !scanner.isInspecting,
              scanner.connectedName != nil, !isBusy, ringTask == nil else { return }
        syncFailure = nil
        syncSummary = nil
        let services = scanner.discoveredCharacteristics
        let shouldValidate = validationEnabled
        validationEnabled = false
        preparing(name: scanner.connectedName ?? "戒指", battery: scanner.battery)
        ringTask = Task {
            defer { ringTask = nil }
            do {
                try Task.checkCancellation()
                let peripheral = try await scanner.releaseForVendorSync()
                try Task.checkCancellation()
                let download = try await sync(peripheral: peripheral, validateSignals: shouldValidate, services: services)
                try Task.checkCancellation()
                let payloads = download.records
                let added = try vitals.merge(download.vitals)
                for payload in payloads {
                    try payload.validate()
                    let id = payload.id
                    var query = FetchDescriptor<SleepRecord>(predicate: #Predicate { $0.id == id })
                    query.fetchLimit = 1
                    if let existing = try context.fetch(query).first { existing.replace(with: payload) }
                    else { context.insert(SleepRecord(payload)) }
                }
                try context.save()
                saved(count: payloads.count, vitals: download.vitals.count)
                syncSummary = "本次已保存睡眠 \(payloads.count) 段，新增或更新体征 \(added) 条。\(payloads.isEmpty ? "暂无睡眠记录，请佩戴过夜后重新连接，届时会自动同步。" : "")\(download.vitals.isEmpty ? "本次没有有效体征，请贴合佩戴并完成测量后重新连接。" : "体征可在“体征记录”中查看。")\(download.rejected > 0 ? "部分睡眠格式尚未验证，未保存。" : "")"
            } catch is CancellationError {
                cancel()
            } catch {
                context.rollback()
                reportFailure(error)
                syncFailure = error.localizedDescription
            }
        }
    }

    func preparing(name: String, battery: Int?) {
        deviceName = name
        self.battery = battery.flatMap { DeviceBatteryReading(level: $0, isPercentage: true) }
        isBusy = true
        record("正在切换到厂商数据通道…")
    }

    func sync(peripheral: CBPeripheral, validateSignals: Bool = false, services: [String: [String]] = [:]) async throws -> VeepooDecodedSleep {
        guard Self.enabled, continuation == nil else { isBusy = false; throw VeepooImportError.unavailable }
        attempt = UUID()
        let token = attempt
        events = []; progress = nil; rejectedCount = 0; reading = false; isBusy = true
        validating = validateSignals
        if validating { validation.begin(device: peripheral.identifier, services: services) }
        record("正在连接并验证设备…")
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { callback in
                continuation = callback
                #if SLEEP_VEEPOO
                let current = STVeepooBridge()
                bridge = current
                current.validationEnabled = validateSignals
                current.validationData = { [weak self] snapshot in
                    guard let self, self.attempt == token, self.continuation != nil, self.validating else { return }
                    self.validation.receive(snapshot as? [String: Any] ?? [:])
                    self.validation.checkpoint()
                    if snapshot["phase"] as? String == "signals" { self.armTimeout(seconds: 60, token: token) }
                }
                current.batteryChanged = { [weak self] isPercent, isLow, level in
                    guard let self, self.attempt == token, self.continuation != nil,
                          let reading = DeviceBatteryReading(level: Int(level), isPercentage: isPercent, isLow: isLow) else { return }
                    self.battery = reading
                    self.record("设备电量：\(reading.text)")
                }
                current.event = { [weak self] message in
                    guard let self, self.attempt == token, self.continuation != nil else { return }
                    self.record(message)
                }
                current.progress = { [weak self] total, day, percent in
                    guard let self, self.attempt == token, self.continuation != nil else { return }
                    if !self.reading { self.reading = true; self.armTimeout(seconds: 180, token: token) }
                    let fraction = min(1, Double(percent) / 100)
                    self.progress = total > 0 ? min(1, (Double(day) + fraction) / Double(total)) : nil
                    self.status = "正在读取历史 · 第 \(day + 1) 天 / \(max(total, day + 1)) 天 · \(min(percent, 100))%"
                    self.persistDiagnostic(force: false)
                }
                current.failed = { [weak self] message in
                    guard let self, self.attempt == token else { return }
                    self.finish(.failure(VeepooImportError.failure(message)))
                }
                current.completed = { [weak self] value in
                    guard let self, self.attempt == token, self.continuation != nil else { return }
                    let raw = value as? [String: Any] ?? [:]
                    self.record("厂商返回 \((raw["sleeps"] as? [Any])?.count ?? 0) 段睡眠、\((raw["vitals"] as? [Any])?.count ?? 0) 条体征窗口")
                    self.record("历史传输已结束，正在验证睡眠分期…")
                    let encoded: Data
                    do { encoded = try JSONSerialization.data(withJSONObject: raw) }
                    catch { self.finish(.failure(VeepooImportError.malformed)); return }
                    let deviceName = self.deviceName
                    DispatchQueue.global(qos: .userInitiated).async {
                        let decoded = Result {
                            try VeepooSleepDecoder.decode(JSONSerialization.jsonObject(with: encoded) as? [String: Any] ?? [:], deviceName: deviceName)
                        }
                        DispatchQueue.main.async {
                            guard self.attempt == token, self.continuation != nil else { return }
                            switch decoded {
                            case .success(let download):
                                self.rejectedCount = download.rejected
                                self.finish(.success(download))
                            case .failure(let error): self.finish(.failure(error))
                            }
                        }
                    }
                }
                armTimeout(seconds: 40, token: token)
                current.start(peripheral: peripheral)
                #else
                finish(.failure(VeepooImportError.unavailable))
                #endif
            }
        } onCancel: { Task { @MainActor [weak self] in self?.cancel() } }
    }

    func cancel() {
        if continuation != nil { finish(.failure(CancellationError())) }
        else { isBusy = false; record("已取消戒指同步") }
    }

    func reportFailure(_ error: Error) {
        isBusy = false
        progress = nil
        if status != error.localizedDescription { record(error.localizedDescription) }
    }

    var diagnosticReport: String {
        (["sleeptongshu · 设备同步诊断", "状态：\(status)", "未保存的异常或不完整记录：\(rejectedCount)"] + events).joined(separator: "\n")
    }

    private func record(_ value: String) {
        status = value
        events.append("\(Date.now.formatted(date: .omitted, time: .standard)) \(value)")
        if validating { validation.note(value) }
        if events.count > 30 { events.removeFirst() }
        persistDiagnostic()
    }

    private func persistDiagnostic(force: Bool = true) {
        guard force || Date.now.timeIntervalSince(lastDiagnosticWrite) >= 1 else { return }
        lastDiagnosticWrite = .now
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let directory = documents.appendingPathComponent("Diagnostics", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data(diagnosticReport.utf8).write(to: directory.appendingPathComponent("veepoo-last-sync.txt"), options: [.atomic, .completeFileProtection])
        } catch { /* Diagnostics must not interrupt a device transfer. */ }
    }

    private func armTimeout(seconds: Double, token: UUID) {
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            guard let self, self.attempt == token, self.continuation != nil else { return }
            self.finish(.failure(VeepooImportError.failure("设备同步超时，已断开连接。请结束其他 App 的同步后重新连接再试。")))
        }
    }

    private func finish(_ result: Result<VeepooDecodedSleep, Error>) {
        guard let callback = continuation else { return }
        continuation = nil
        watchdog?.cancel(); watchdog = nil
        #if SLEEP_VEEPOO
        bridge?.cancel(); bridge = nil
        #endif
        isBusy = false
        switch result {
        case .success(let download):
            progress = 1
            record("同步结束 · 有效睡眠 \(download.records.count) 段 · 有效体征 \(download.vitals.count) 条\(download.rejected > 0 ? " · 部分睡眠未通过验证" : "")")
            if validating { validation.finish(download: download, status: "验证结束 · 已保留收到的数据") }
        case .failure(let error): progress = nil; record(error is CancellationError ? "已取消戒指同步" : error.localizedDescription)
            if validating { validation.finish(download: nil, status: error is CancellationError ? "已取消，保留部分报告" : "本次中断，保留部分报告：\(error.localizedDescription)") }
        }
        validating = false
        callback.resume(with: result)
    }

    func saved(count: Int, vitals: Int) {
        record(count == 0 && vitals == 0
               ? "设备已连接并验证，暂无有效记录；请完成测量或佩戴过夜后再同步"
               : "本机已保存 · 睡眠 \(count) 段 · 体征 \(vitals) 条\(rejectedCount > 0 ? "，部分睡眠未通过验证" : "")")
    }
}
