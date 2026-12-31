import Foundation
import CoreBluetooth
import Combine

enum BLEReadState: Equatable {
    case unchecked, checking, unavailable, waiting, received, timedOut, failed(String)
    var label: String {
        switch self {
        case .unchecked: "尚未检查"
        case .checking: "正在检查"
        case .unavailable: "未发现可用的标准特征"
        case .waiting: "已请求，等待设备数据"
        case .received: "已读取"
        case .timedOut: "未收到数据，可重新读取"
        case .failed(let reason): reason
        }
    }
}

enum BLEStandardAccess {
    static func canRead(service: String, characteristic: String) -> Bool {
        [("180F", "2A19"), ("180A", "2A24"), ("180D", "2A37"), ("1810", "2A35"), ("1822", "2A5E"), ("1822", "2A5F")].contains { $0 == service && $1 == characteristic }
    }
    static func canSubscribe(service: String, characteristic: String) -> Bool {
        [("180D", "2A37"), ("1810", "2A35"), ("1822", "2A5E"), ("1822", "2A5F")].contains { $0 == service && $1 == characteristic }
    }
}

struct NearbyRing: Identifiable {
    let peripheral: CBPeripheral
    var name: String
    var rssi: Int
    var id: UUID { peripheral.identifier }
}

@MainActor
final class RingScanner: NSObject, ObservableObject {
    @Published private(set) var devices: [NearbyRing] = []
    @Published private(set) var isScanning = false
    @Published private(set) var connectedName: String?
    @Published private(set) var connectingID: UUID?
    @Published private(set) var status = "尚未连接设备"
    @Published private(set) var battery: Int?
    @Published private(set) var modelNumber: String?
    @Published private(set) var liveHeartRate: Int?
    @Published private(set) var supportsHeartRate = false
    @Published private(set) var isInspecting = false
    @Published private(set) var batteryState = BLEReadState.unchecked
    @Published private(set) var modelState = BLEReadState.unchecked
    @Published private(set) var heartRateState = BLEReadState.unchecked
    @Published private(set) var discoveredServices: [String] = []
    @Published private(set) var discoveredCharacteristics: [String: [String]] = [:]
    @Published private(set) var readErrors: [String] = []
    @Published private(set) var veepooChannelDetected = false
    @Published private(set) var isHandingOff = false
    @Published private(set) var rememberedDevices: [RememberedDevice] = []
    @Published private(set) var latestVitals: [WearableVital] = []
    @Published private(set) var wearableChannelDetected = false
    @Published private(set) var wearableProbeAvailable = false
    let wearable = WearableProbeClient()
    let encryptedBand = EncryptedBandStore()
    @Published private(set) var isReadingQCBand = false
    @Published private(set) var isLocatingHKBand = false
    @Published private(set) var hkBandLocationMessage: String?
    @Published private(set) var hkBandCharging = false
    @Published private(set) var hkBandMeasuring: VitalKind?
    @Published private(set) var hkBandMeasurementMessage: String?
    @Published private(set) var qcBandSummary: String?
    var saveQCBandSleep: (([SleepPayload]) throws -> Void)?
    var saveQCBandVitals: (([WearableVital]) throws -> Void)?
    private var didStartQCBandOnConnection = false
    private let qcBand = STQCBandBridge()
    private var playbackWatch: SmartSleepStop?
    private var playbackReadStarted: Date?
    private var nextPlaybackRead = Date.distantPast
    private var hkRefreshTask: Task<Void, Never>?
    private var hkWatching = false
    private var hkNextRead = Date.distantPast
    private var hkIgnoreReportsUntil = Date.distantPast
    private var foregroundReadPending = false
    private var foregroundRetry: Task<Void, Never>?
    @Published private(set) var isReadingKB09 = false
    @Published private(set) var isLocatingKB06 = false
    @Published private(set) var kb06LocationMessage: String?
    @Published private(set) var kb06Measuring: VitalKind?
    @Published private(set) var kb06Stopping = false
    @Published private(set) var kb06MeasurementMessage: String?
    var canMeasureKB06: Bool { kbModel == "KB06" && (kb09Protocol ?? 0) >= 100 }
    @Published private(set) var pollingKB06 = false
    @Published private(set) var kb06PollMessage: String?
    private var kb06Schedule = KB06PollSchedule()
    private var kb06PollTask: Task<Void, Never>?
    var kbBusy: Bool { isReadingKB09 || pollingKB06 || isLocatingKB06 || updatingMonitor != nil || kb06Measuring != nil }
    @Published private(set) var kb09Summary: String?
    @Published private(set) var kbMonitors: [KBMonitor: KBMonitor.Setting] = [:]
    @Published private(set) var kbEnabledSince: [KBMonitor: Date] = [:]
    @Published private(set) var updatingMonitor: KBMonitor?
    @Published private(set) var monitorMessage: String?
    private var kb09Protocol: Int?
    var saveDeviceSteps: (([DeviceStepDay]) throws -> Void)?
    private var kb09Task: Task<Void, Never>?
    #if canImport(HwBluetoothSDK)
    private lazy var kb09 = KB09Client()
    #endif
    var kbModel: String { DevicePresentation.family(connectedName).title }
    var kb09Key: String? {
        #if DEBUG
        if connectedName == "KB09 · 界面测试", ProcessInfo.processInfo.arguments.contains("-ui-testing") {
            return WearableVital.deviceKey("ui-testing-kb09")
        }
        #endif
        guard DevicePresentation.family(connectedName).isKB, let connected else { return nil }
        return WearableVital.deviceKey(connected.identifier.uuidString)
    }
    @Published private(set) var encryptedBandChannelDetected = false
    private var wearableWriter: CBCharacteristic?
    private var wearableNotify: CBCharacteristic?
    private var wearableStarted = false
    private let rememberedStorage = RememberedDeviceStorage(defaults: .standard)
    @Published private(set) var pendingReconnect: RememberedDevice?
    private var cachedReconnect: RememberedDevice?
    private var inspectionTimeout: Task<Void, Never>?
    private var pendingServices: Set<String> = []
    private var inspectedAt: Date?
    private var central: CBCentralManager?
    private var connected: CBPeripheral?
    private var selectedName: String?
    private var wantsScan = false
    private var scanTimeout: Task<Void, Never>?
    private var connectionTimeout: Task<Void, Never>?
    private var automaticConnection = BIOAutoConnectionPolicy()
    private var automaticSearchTask: Task<Void, Never>?
    private var automaticConnectionActive = false
    private var isAutomaticScan = false
    private var isAutomaticConnection = false

    /// Saved devices and historical reports must not expose a disconnected capability.
    var isBIO7349Connected: Bool {
        guard let connectedName else { return false }
        return BIOAutoConnectionPolicy.recognizes(connectedName)
    }

    override init() {
        super.init()
        rememberedDevices = rememberedStorage.load().filter { $0.verifiedRing == true || $0.verifiedWearable == true || $0.verifiedConnection == true || RingDevicePolicy.recognizes(name: $0.name) }
        automaticConnection.excluded = rememberedStorage.loadBIOAutoExclusions()
        wearable.onRealtimeVitals = { [weak self] values in
            guard let self, let peripheral = self.connected else { return }
            self.latestVitals = values.map { self.makeVital($0.0, value: $0.1, peripheral: peripheral) }
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing"), ProcessInfo.processInfo.arguments.contains("-ui-testing-probe") {
            wearableProbeAvailable = true
        }
        if ProcessInfo.processInfo.arguments.contains("-ui-testing") {
            if ProcessInfo.processInfo.arguments.contains("-ui-testing-bio-connected") { connectedName = "BIO-7349" }
            else if ProcessInfo.processInfo.arguments.contains("-ui-testing-kb09-connected") {
                connectedName = "KB09 · 界面测试"
                status = "已连接 · \(kbModel)"
            }
            else if let model = QCBandSleep.testConnection {
                connectedName = model + " · 界面测试"
                status = "已连接 · 示例设备"
                battery = 72
                batteryState = .received
            }
            else if ProcessInfo.processInfo.arguments.contains("-ui-testing-other-connected") { connectedName = "BPH6-6886" }
        }
        #endif
    }

    /// Foreground-only; the first Bluetooth permission prompt still requires a manual search.
    func setAutomaticConnectionActive(_ active: Bool) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing") { return }
        #endif
        guard automaticConnectionActive != active else { return }
        automaticConnectionActive = active
        if active {
            resumeAutomaticConnection()
            if connectedName != nil && (canControlHKBand || kb09Key != nil) {
                foregroundReadPending = true
                refreshForegroundHistory()
            }
        } else {
            kb06PollTask?.cancel()
            foregroundRetry?.cancel()
            foregroundReadPending = false
            hkRefreshTask?.cancel()
            releaseHKListener()
            automaticSearchTask?.cancel()
            if isAutomaticScan { stopScan(userInitiated: false) }
            if isAutomaticConnection, connectingID != nil { disconnect(userInitiated: false) }
        }
    }

    private func refreshForegroundHistory() {
        guard automaticConnectionActive, foregroundReadPending else { return }
        if kbBusy || isReadingQCBand || isLocatingHKBand || isInspecting || playbackReadStarted != nil {
            foregroundRetry?.cancel()
            foregroundRetry = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
                self?.refreshForegroundHistory()
            }
            return
        }
        foregroundReadPending = false
        if kb09Key != nil { syncKB09() }
        else if canControlHKBand { syncQCBand() }
    }

    private func releaseHKListener() {
        if hkWatching {
            hkWatching = false
            qcBand.cancel()
        }
    }

    private func hkSleepChanged() {
        guard automaticConnectionActive, canControlHKBand, Date.now >= hkIgnoreReportsUntil else { return }
        let early = Date.now.addingTimeInterval(2)
        guard hkNextRead > early else { return }
        hkNextRead = early
        scheduleHKRefresh()
    }

    private func scheduleHKRefresh() {
        hkRefreshTask?.cancel()
        guard !foregroundReadPending, automaticConnectionActive, canControlHKBand, let peripheral = connected,
              !isReadingQCBand, !isLocatingHKBand else { return }
        if playbackWatch == nil && !hkWatching {
            hkWatching = qcBand.watchSleep(peripheral: peripheral) { [weak self] event, _ in
                guard event == .refresh, let self, self.connected === peripheral, self.hkWatching else { return }
                self.hkSleepChanged()
            }
        }
        let delay = max(1, hkNextRead.timeIntervalSinceNow)
        hkRefreshTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard let self, !Task.isCancelled, self.connected === peripheral,
                  self.automaticConnectionActive, self.canControlHKBand else { return }
            if self.playbackReadStarted != nil {
                self.hkNextRead = Date.now.addingTimeInterval(5)
                self.scheduleHKRefresh()
            } else {
                #if DEBUG
                print("HKSync automatic refresh")
                #endif
                self.syncQCBand()
            }
        }
    }

    private var canAutomaticallyConnect: Bool {
        automaticConnectionActive && !automaticConnection.isPaused && connected == nil &&
        connectingID == nil && pendingReconnect == nil && !isHandingOff && !encryptedBand.isBusy
    }

    private func resumeAutomaticConnection() {
        guard canAutomaticallyConnect, let saved = automaticConnection.preferred(in: rememberedDevices) else { return }
        guard let central else {
            guard CBManager.authorization == .allowedAlways else { return }
            self.central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
            return
        }
        guard central.state == .poweredOn, !isScanning else { return }
        if automaticConnection.canRetrieve(saved.id),
           automaticConnection.accepts(id: saved.id, remembered: rememberedDevices),
           let peripheral = central.retrievePeripherals(withIdentifiers: [saved.id]).first,
           peripheral.state != .disconnecting {
            connectDevice(NearbyRing(peripheral: peripheral, name: saved.name, rssi: 0), automatically: true)
            return
        }
        isAutomaticScan = true
        wantsScan = true
        beginScanIfReady()
    }

    private func scheduleAutomaticConnection(after seconds: TimeInterval) {
        automaticSearchTask?.cancel()
        guard canAutomaticallyConnect, central?.state == .poweredOn else { return }
        automaticSearchTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.resumeAutomaticConnection()
        }
    }

    private func allowManualConnection(to id: UUID) {
        automaticSearchTask?.cancel()
        automaticConnection.pause()
        automaticConnection.excluded.remove(id)
        rememberedStorage.saveBIOAutoExclusions(automaticConnection.excluded)
    }

    func reconnect(_ device: RememberedDevice) {
        guard !isHandingOff, !encryptedBand.isBusy, connected?.identifier != device.id,
              pendingReconnect?.id != device.id else { return }
        allowManualConnection(to: device.id)
        if connected != nil || connectingID != nil { disconnect(userInitiated: false) }
        else { stopScan(userInitiated: false) }
        pendingReconnect = device
        status = "正在重连 \(device.name)…"
        if central == nil { central = CBCentralManager(delegate: self, queue: .main) }
        else { reconnectIfReady() }
    }

    private func reconnectIfReady() {
        guard let central, central.state == .poweredOn, let device = pendingReconnect else { return }
        guard let peripheral = central.retrievePeripherals(withIdentifiers: [device.id]).first,
              peripheral.state != .disconnecting else {
            searchForSavedDevice(device)
            return
        }
        pendingReconnect = nil
        cachedReconnect = device
        connectDevice(NearbyRing(peripheral: peripheral, name: device.name, rssi: 0), automatically: false)
    }

    private func searchForSavedDevice(_ device: RememberedDevice) {
        pendingReconnect = device
        isAutomaticScan = false
        wantsScan = true
        beginScanIfReady()
    }

    private func handleLostPairing(_ error: Error?) -> Bool {
        guard (error as? CBError)?.code == .peerRemovedPairingInformation else { return false }
        let name = selectedName ?? connectedName ?? "手环"
        disconnect()
        status = "\(name) 的配对已失效。请在 iPhone「设置 → 蓝牙」中忽略此设备，再回 App 重新连接。"
        return true
    }

    func forget(_ device: RememberedDevice) {
        do { try encryptedBand.forget(device.id) }
        catch { status = "设备凭证未能移除，请重试。"; return }
        if pendingReconnect?.id == device.id { stopScan() }
        automaticConnection.excluded.insert(device.id)
        rememberedStorage.saveBIOAutoExclusions(automaticConnection.excluded)
        if connected?.identifier == device.id || connectingID == device.id { disconnect() }
        rememberedDevices.removeAll { $0.id == device.id }
        rememberedStorage.save(rememberedDevices)
    }

    var diagnosticReport: String {
        if kb09Key != nil {
            let version = kb09Protocol.map(String.init) ?? "未返回"
            return ["\(kbModel) · 华沃 SDK", "协议版本：\(version)", status, kb09Summary].compactMap { $0 }.joined(separator: "\n")
        }
        var lines = ["sleeptongshu · 蓝牙读取诊断", "设备：\(connectedName ?? "未连接")",
                     "检查时间：\(inspectedAt?.formatted(date: .numeric, time: .standard) ?? "尚未检查")",
                     "状态：\(status)", "电量：\(batteryState.label)", "型号：\(modelNumber ?? modelState.label)",
                     "心率：\(heartRateState.label)",
                     "历史睡眠：\(wearableProbeAvailable ? "新设备接入结果见本地接入报告" : VeepooRingClient.enabled && veepooChannelDetected ? "通道检查完成后自动同步" : "未识别到受支持的数据通道")"]
        if discoveredServices.isEmpty { lines.append("尚未发现服务，或设备未开放服务。") }
        for service in discoveredServices {
            lines.append("服务 \(service)")
            lines += (discoveredCharacteristics[service] ?? []).map { "  \($0)" }
        }
        lines += readErrors.map { "读取提示：\($0)" }
        if canControlHKBand {
            lines.append("已完成本机绑定与校时。")
            if let qcBandSummary { lines.append(qcBandSummary) }
        } else {
            lines.append("仅读取已支持的标准数据及已识别通道的文档化查询；不修改新设备设置。历史记录另存于本地接入报告。")
        }
        return lines.joined(separator: "\n")
    }

    func inspectDevice() {
        if kb09Key != nil { syncKB09(); return }
        if canControlHKBand { syncQCBand(); return }
        guard let connected, connected.state == .connected, !isInspecting, !isReadingQCBand, !isLocatingHKBand else { return }
        stopPlaybackWatch()
        inspectionTimeout?.cancel()
        wearable.cancel()
        encryptedBandChannelDetected = false
        wearableChannelDetected = false; wearableProbeAvailable = false; wearableWriter = nil; wearableNotify = nil; wearableStarted = false
        inspectedAt = .now
        isInspecting = true
        battery = nil; modelNumber = nil; liveHeartRate = nil; supportsHeartRate = false
        batteryState = .checking; modelState = .checking; heartRateState = .checking
        discoveredServices = []; discoveredCharacteristics = [:]; readErrors = []; pendingServices = []
        veepooChannelDetected = false
        latestVitals = []
        status = connectingID == nil ? "已连接 · 正在检查可读取的数据" : "正在检查手环数据通道"
        // Inventory all services, but only read/subscribe to explicitly supported standard characteristics.
        connected.discoverServices(nil)
        inspectionTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(12)) } catch { return }
            guard let self else { return }
            let timedOut = [self.batteryState, self.modelState, self.heartRateState].contains { $0 == .checking || $0 == .waiting }
            if self.batteryState == .checking || self.batteryState == .waiting { self.batteryState = .timedOut }
            if self.modelState == .checking || self.modelState == .waiting { self.modelState = .timedOut }
            if self.heartRateState == .checking || self.heartRateState == .waiting { self.heartRateState = .timedOut }
            if self.isInspecting && DevicePresentation.family(self.selectedName).isHKBand {
                self.failBandSetup("手环服务检查超时，请重新连接")
                return
            }
            if self.isInspecting { self.recordError("服务检查超时，请重新读取或重连设备。") }
            self.isInspecting = false
            if timedOut && !self.wearableChannelDetected { self.status = "已连接 · 部分数据未收到，见下方状态" }
        }
    }

    private func recordError(_ message: String) {
        if !readErrors.contains(message) { readErrors.append(message) }
        if readErrors.count > 20 { readErrors.removeFirst() }
    }

    private func setState(_ state: BLEReadState, characteristic: CBCharacteristic) {
        switch (characteristic.service?.uuid.uuidString, characteristic.uuid.uuidString) {
        case ("180F", "2A19"): batteryState = state; if state != .received { battery = nil }
        case ("180A", "2A24"): modelState = state; if state != .received { modelNumber = nil }
        case ("180D", "2A37"): heartRateState = state; if state != .received { liveHeartRate = nil }
        default: break
        }
    }

    private func failBandSetup(_ message: String) {
        let id = connected?.identifier
        disconnect(userInitiated: false)
        status = message
        if let id { scheduleAutomaticConnection(after: automaticConnection.failed(id)) }
    }

    private func publishBoundBand(_ name: String, id: UUID) {
        rememberedDevices.removeAll { $0.id == id }
        rememberedDevices.insert(RememberedDevice(id: id, name: name, lastConnected: .now, verifiedConnection: true), at: 0)
        rememberedStorage.save(rememberedDevices)
        if automaticConnection.isPaused { automaticConnection.resume() }
        automaticConnection.succeeded(id)
        cachedReconnect = nil
        isAutomaticConnection = false
        connectingID = nil
        connectedName = name
        status = "已连接 · \(name)"
    }

    private func finishInspectionIfReady() {
        guard pendingServices.isEmpty else { return }
        isInspecting = false
        if batteryState == .checking { batteryState = .unavailable }
        if modelState == .checking { modelState = .unavailable }
        if heartRateState == .checking { heartRateState = .unavailable }
        if let name = selectedName, DevicePresentation.family(name).isHKBand, let peripheral = connected {
            guard connectingID == peripheral.identifier else { return }
            inspectionTimeout?.cancel()
            guard STQCBandBridge.matches(services: discoveredServices), !wearableChannelDetected,
                  !veepooChannelDetected, !encryptedBandChannelDetected else {
                failBandSetup("手环数据通道不可用，未完成绑定")
                return
            }
            status = "正在注册 \(name) 并校准时间"
            qcBand.prepareBand(peripheral: peripheral) { [weak self] ready in
                guard let self, self.connected === peripheral, self.connectingID == peripheral.identifier else { return }
                guard ready, peripheral.state == .connected else {
                    self.failBandSetup("手环注册或校时失败，请重新连接")
                    return
                }
                self.publishBoundBand(name, id: peripheral.identifier)
                self.syncQCBandIfNeeded()
            }
            return
        }
        status = encryptedBandChannelDetected ? "已连接 · 加密设备需验证已有绑定凭证" : wearableChannelDetected ? "已连接 · 自动读取数据，进度见下方" : veepooChannelDetected ? "已连接 · 即将自动同步" : "已连接 · 未发现可用的睡眠同步通道"
        #if DEBUG
        if DevicePresentation.family(connectedName).isHKBand || canReadQCBand {
            print("HKSync model=\(hkModel) ready=\(canReadQCBand)")
        }
        #endif
        if canReadQCBand { status = "已连接 · \(hkModel)" }
        else if veepooChannelDetected, !VeepooRingClient.enabled { status = "已连接 · 读取需使用 Veepoo SDK 真机版" }
        else if DevicePresentation.family(connectedName).isHKBand, !STQCBandBridge.isAvailable() {
            status = "已连接 · 此安装包未包含手环 SDK"
        }
        if let connected {
            rememberedDevices.removeAll { $0.id == connected.identifier }
            rememberedDevices.insert(RememberedDevice(id: connected.identifier, name: connectedName ?? "设备", lastConnected: .now,
                                                       verifiedRing: veepooChannelDetected, verifiedWearable: wearableChannelDetected, verifiedConnection: true), at: 0)
            rememberedStorage.save(rememberedDevices)
        }
        syncQCBandIfNeeded()
        if encryptedBandChannelDetected, let connected, encryptedBand.hasCredential(connected.identifier) {
            startEncryptedBandSync()
            return
        }
        if !wearableChannelDetected, !wearableStarted, let connected,
           WearableGatt.reportedFirmware(for: connectedName ?? "") != nil {
            wearableStarted = true; wearableProbeAvailable = true
            wearable.prepare(name: connectedName ?? "设备", id: connected.identifier,
                             services: discoveredServices, characteristics: discoveredCharacteristics)
            wearable.fail("已连接，但未发现兼容的数据接口；服务信息已存入报告")
        }
        if wearableChannelDetected, !wearableStarted, let connected, let wearableNotify {
            wearableStarted = true; wearableProbeAvailable = true
            wearable.prepare(name: connectedName ?? "设备", id: connected.identifier,
                             services: discoveredServices, characteristics: discoveredCharacteristics)
            let session = wearable.sessionID
            // CoreBluetooth need not emit another state callback for an already-active
            // subscription. Refreshing a connected device must start the read immediately.
            if wearableNotify.isNotifying, let wearableWriter {
                wearable.start(peripheral: connected, writer: wearableWriter)
            } else { connected.setNotifyValue(true, for: wearableNotify) }
            Task { [weak self] in
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                guard let self, self.connected?.identifier == connected.identifier,
                      self.wearable.sessionID == session, !self.wearable.isBusy,
                      self.wearableNotify === wearableNotify,
                      self.wearable.report?.finishedAt == nil else { return }
                self.wearable.fail("数据接收未能开启，请重新连接")
            }
        }
    }

    func scan() {
        guard connected == nil, connectingID == nil, !isHandingOff, !encryptedBand.isBusy else { return }
        automaticConnection.pause()
        automaticSearchTask?.cancel()
        isAutomaticScan = false
        wantsScan = true
        if central == nil { central = CBCentralManager(delegate: self, queue: .main) }
        else { beginScanIfReady() }
    }

    private func beginScanIfReady() {
        guard let central, central.state == .poweredOn, wantsScan,
              connected == nil, connectingID == nil, !isHandingOff, !encryptedBand.isBusy else { return }
        scanTimeout?.cancel()
        devices.removeAll()
        isScanning = true
        status = pendingReconnect.map { "正在查找 \($0.name)…" }
            ?? (isAutomaticScan ? "正在自动查找睡眠设备…" : "正在搜索附近蓝牙设备…")
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: !isAutomaticScan])
        scanTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(12)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.stopScan(userInitiated: false)
        }
    }

    func stopScan(userInitiated: Bool = true) {
        let wasAutomatic = isAutomaticScan
        let saved = pendingReconnect
        pendingReconnect = nil
        if userInitiated { automaticConnection.pause(); automaticSearchTask?.cancel() }
        scanTimeout?.cancel()
        wantsScan = false
        central?.stopScan()
        isScanning = false
        isAutomaticScan = false
        if connectedName == nil && connectingID == nil && central?.state == .poweredOn {
            if let saved {
                status = userInitiated ? "已取消重连" : "未找到 \(saved.name)，请靠近设备并断开其他 App 的连接后重试"
            } else {
                status = wasAutomatic ? "等待睡眠设备靠近，稍后自动重试" : devices.isEmpty ? "未发现蓝牙设备，请靠近手机并确认设备有电" : "发现 \(devices.count) 台蓝牙设备"
            }
        }
        if !userInitiated { scheduleAutomaticConnection(after: 48) }
    }

    func connect(_ device: NearbyRing) {
        guard !isHandingOff, !encryptedBand.isBusy, connected?.identifier != device.id else { return }
        allowManualConnection(to: device.id)
        if connected != nil { disconnect(userInitiated: false) }
        connectDevice(device, automatically: false)
    }

    private func connectDevice(_ device: NearbyRing, automatically: Bool) {
        guard connectingID == nil, connected == nil, !encryptedBand.isBusy, !isHandingOff, let central, central.state == .poweredOn else { return }
        connectingID = device.id
        automaticSearchTask?.cancel()
        isAutomaticConnection = automatically
        #if DEBUG
        if automatically { print("BandAuto connecting=\(DevicePresentation.family(device.name).title)") }
        #endif
        stopScan(userInitiated: false)
        connected = device.peripheral
        selectedName = device.name
        status = "正在连接 \(device.name)…"
        if DevicePresentation.family(device.name).isKB {
            connectKB09(device)
            return
        }
        central.connect(device.peripheral)
        connectionTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(15)) } catch { return }
            guard !Task.isCancelled, let self, self.connectingID == device.id else { return }
            let saved = self.cachedReconnect
            self.disconnect(userInitiated: false)
            if let saved { self.searchForSavedDevice(saved); return }
            self.status = "连接超时，请确认设备可配对后重试"
            let delay = self.automaticConnection.failed(device.id)
            self.scheduleAutomaticConnection(after: delay)
        }
    }

    func disconnect(userInitiated: Bool = true) {
        foregroundReadPending = false
        foregroundRetry?.cancel()
        hkRefreshTask?.cancel()
        releaseHKListener()
        stopPlaybackWatch(resume: false)
        hkIgnoreReportsUntil = .distantPast
        hkNextRead = .distantPast
        if DevicePresentation.family(selectedName).isHKBand { qcBand.cancel() }
        let usingKB09 = DevicePresentation.family(selectedName).isKB
        kb09Task?.cancel()
        kb09Task = nil
        kb06PollTask?.cancel()
        kb06PollTask = nil
        kb06Schedule = KB06PollSchedule()
        pollingKB06 = false
        kb06PollMessage = nil
        kbEnabledSince = [:]
        #if canImport(HwBluetoothSDK)
        if usingKB09 { kb09.disconnected = nil; kb09.disconnect() }
        #endif
        kb09Protocol = nil
        kbMonitors = [:]
        updatingMonitor = nil
        monitorMessage = nil
        kb09Summary = nil
        isReadingKB09 = false
        isLocatingKB06 = false
        kb06LocationMessage = nil
        kb06Measuring = nil
        kb06Stopping = false
        kb06MeasurementMessage = nil
        cancelQCBandRead(resume: false)
        if isLocatingHKBand { qcBand.cancel() }
        isLocatingHKBand = false
        hkBandLocationMessage = nil
        hkBandCharging = false
        hkBandMeasurementMessage = nil
        didStartQCBandOnConnection = false
        qcBandSummary = nil
        if userInitiated { automaticConnection.pause() }
        automaticSearchTask?.cancel()
        stopScan(userInitiated: false)
        automaticSearchTask?.cancel()
        isAutomaticConnection = false
        wearable.cancel()
        encryptedBandChannelDetected = false
        wearableChannelDetected = false; wearableProbeAvailable = false; wearableWriter = nil; wearableNotify = nil; wearableStarted = false
        pendingReconnect = nil
        cachedReconnect = nil
        connectionTimeout?.cancel()
        inspectionTimeout?.cancel()
        if let connected, !usingKB09 { central?.cancelPeripheralConnection(connected) }
        connected = nil
        connectingID = nil
        connectedName = nil
        selectedName = nil
        battery = nil
        modelNumber = nil
        liveHeartRate = nil
        supportsHeartRate = false
        isInspecting = false
        batteryState = .unchecked; modelState = .unchecked; heartRateState = .unchecked
        discoveredServices = []; discoveredCharacteristics = [:]; readErrors = []; pendingServices = []; inspectedAt = nil
        veepooChannelDetected = false
        status = "已断开连接"
    }

    private func connectKB09(_ device: NearbyRing) {
        #if canImport(HwBluetoothSDK)
        let model = DevicePresentation.family(device.name).title
        kb09.disconnected = { [weak self] in self?.kb09Failed(device.id, "\(model) 已断开连接") }
        kb09Task = Task { [weak self] in
            guard let self else { return }
            do {
                try await kb09.connect(id: device.id)
                guard !Task.isCancelled, connectingID == device.id else { return }
                cachedReconnect = nil
                status = "正在绑定并校时，如手环提示请确认"
                let version = try await kb09.prepare { value in
                    self.battery = value
                    self.batteryState = .received
                }
                guard !Task.isCancelled, connectingID == device.id else { return }
                kb09Protocol = version
                publishBoundBand(device.name, id: device.id)
                syncKB09()
            } catch {
                guard !Task.isCancelled else { return }
                kb09Failed(device.id, error.localizedDescription)
            }
        }
        #else
        disconnect()
        status = "此安装包未包含 KB 系列 SDK"
        #endif
    }

    private func kb09Failed(_ id: UUID, _ message: String) {
        guard connected?.identifier == id else { return }
        let saved = cachedReconnect
        disconnect(userInitiated: false)
        if let saved { searchForSavedDevice(saved); return }
        status = message
        let delay = automaticConnection.failed(id)
        scheduleAutomaticConnection(after: delay)
    }

    func measureKB06() {
        #if canImport(HwBluetoothSDK)
        guard canMeasureKB06, !kbBusy, let key = kb09Key, let name = connectedName, let saveQCBandVitals else { return }
        kb06Measuring = .heart
        kb06LocationMessage = nil
        kb06MeasurementMessage = nil
        kb09Task = Task { [weak self] in
            guard let self else { return }
            var messages: [String] = []
            for kind in [VitalKind.heart, .oxygen] {
                guard !Task.isCancelled, kb09Key == key else { return }
                kb06Measuring = kind
                do {
                    let measured = try await kb09.measure(kind)
                    guard !Task.isCancelled, kb09Key == key else { return }
                    if let result = measured.result {
                        let point = WearableVital(device: key, deviceLabel: name + " · " + key.prefix(6),
                                                  date: result.date, kind: kind, value: result.value, origin: "KB06 · 佩戴测量")
                        do {
                            try saveQCBandVitals([point])
                            messages.append(kind.title + "已保存")
                            #if DEBUG
                            print("KB06: manual saved \(kind.rawValue)")
                            #endif
                        } catch { messages.append(kind.title + "保存失败") }
                    } else { messages.append(kind.title + "未返回有效值") }
                } catch {
                    guard !Task.isCancelled, kb09Key == key else { return }
                    kb06MeasurementMessage = (messages + [kind.title + "：" + error.localizedDescription]).joined(separator: " · ")
                    if error as? KB09Client.Failure != .stop { kb06Measuring = nil }
                    return
                }
                kb06MeasurementMessage = messages.joined(separator: " · ")
                if kind == .heart { try? await Task.sleep(for: .seconds(1)) }
            }
            if !Task.isCancelled { kb06Measuring = nil }
        }
        #endif
    }

    func stopKB06Measurement() {
        #if canImport(HwBluetoothSDK)
        guard kb06Measuring != nil, !kb06Stopping, let key = kb09Key else { return }
        kb06Stopping = true
        kb09Task?.cancel()
        kb09.interruptMeasurement()
        kb09Task = Task { [weak self] in
            guard let self else { return }
            defer { if !Task.isCancelled { kb06Stopping = false } }
            do {
                try await kb09.stopMeasurement()
                guard !Task.isCancelled, kb09Key == key else { return }
                kb06Measuring = nil
                kb06MeasurementMessage = "已停止测量"
            } catch {
                if !Task.isCancelled, kb09Key == key { kb06MeasurementMessage = error.localizedDescription }
            }
        }
        #endif
    }

    func locateKB06() {
        #if canImport(HwBluetoothSDK)
        guard kbModel == "KB06", let key = kb09Key, !kbBusy else { return }
        isLocatingKB06 = true
        kb06LocationMessage = nil
        kb09Task = Task { [weak self] in
            guard let self else { return }
            let sent = try? await kb09.locate()
            guard !Task.isCancelled, key == kb09Key else { return }
            isLocatingKB06 = false
            kb06LocationMessage = sent == true ? "已发送查找指令，请留意手环震动" : "未收到查找确认，请靠近手环后重试"
        }
        #endif
    }

    private func scheduleKB06Poll() {
        #if canImport(HwBluetoothSDK)
        kb06PollTask?.cancel()
        kb06PollTask = nil
        guard let delay = kb06Schedule.delay(now: .now, active: automaticConnectionActive,
                                            ready: canMeasureKB06, busy: kbBusy) else { return }
        kb06PollTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            self.pollKB06()
        }
        #endif
    }

    #if canImport(HwBluetoothSDK)
    private func pollKB06() {
        guard automaticConnectionActive, canMeasureKB06, let id = connected?.identifier,
              let name = connectedName, let version = kb09Protocol, let saveQCBandVitals else { return }
        guard !kbBusy else { scheduleKB06Poll(); return }
        pollingKB06 = true
        kb06PollMessage = nil
        kb06Schedule.reset(from: .now)
        kb09Task = Task { [weak self] in
            guard let self else { return }
            defer {
                if !Task.isCancelled {
                    pollingKB06 = false
                    scheduleKB06Poll()
                }
            }
            do {
                let history = try await kb09.read(version: version, model: "KB06", vitalsOnly: true) { _ in }
                let samples = await Task.detached(priority: .utility) {
                    history.decode(deviceID: id, name: name).vitals
                }.value
                guard !Task.isCancelled, connected?.identifier == id else { return }
                if !samples.isEmpty { try saveQCBandVitals(samples) }
                if !history.issues.isEmpty { kb06PollMessage = "部分体征未读取：" + history.issues.joined(separator: "、") }
                #if DEBUG
                print("KB06: foreground poll completed, samples=\(samples.count)")
                #endif
            } catch {
                guard !Task.isCancelled, connected?.identifier == id else { return }
                kb06PollMessage = "体征自动同步未完成，请稍后重试"
            }
        }
    }
    #endif

    func updateMonitor(_ kind: KBMonitor, enabled: Bool) {
        #if canImport(HwBluetoothSDK)
        guard kbModel == "KB06", let key = kb09Key, !kbBusy,
              let current = kbMonitors[kind], current.enabled != enabled else { return }
        updatingMonitor = kind
        monitorMessage = nil
        kb09Task = Task { [weak self] in
            guard let self else { return }
            let actual = try? await kb09.setMonitor(kind, enabled: enabled)
            guard !Task.isCancelled, key == kb09Key else { return }
            kbMonitors[kind] = actual
            updatingMonitor = nil
            if actual?.enabled != enabled {
                monitorMessage = kind.rawValue + "设置未确认，请重新同步"
            } else {
                kbEnabledSince[kind] = enabled ? .now : nil
            }
        }
        #endif
    }

    func syncKB09() {
        #if canImport(HwBluetoothSDK)
        guard kb09Key != nil, !kbBusy, let id = connected?.identifier, let name = connectedName,
              let saveQCBandSleep, let saveQCBandVitals, let saveDeviceSteps else { return }
        isReadingKB09 = true
        kb06PollMessage = nil
        kb06LocationMessage = nil
        kbMonitors = [:]
        monitorMessage = nil
        kb09Summary = nil
        status = "正在读取 \(kbModel) 设备信息"
        kb09Task = Task { [weak self] in
            guard let self else { return }
            defer {
                if !Task.isCancelled {
                    isReadingKB09 = false
                    if canMeasureKB06 {
                        kb06Schedule.reset(from: .now)
                        scheduleKB06Poll()
                    }
                }
            }
            do {
                let version = kb09Protocol ?? 0
                #if DEBUG
                print("\(kbModel): protocol=\(version)")
                #endif
                if kbModel == "KB06", version >= 100 {
                    kb09.listenForVitals(id: id) { [weak self] reading, live in
                        guard let self, self.connected?.identifier == id else { return }
                        guard var point = KB09History(readings: [reading]).decode(deviceID: id, name: name).vitals.first else { return }
                        if live { point.origin = "KB06 · 实时回传（手机接收时间）" }
                        do {
                            try saveQCBandVitals([point])
                            #if DEBUG
                            print("KB06: saved \(point.kind.rawValue), live=\(live)")
                            #endif
                        }
                        catch { self.monitorMessage = "未能保存手环回传的体征，请重新同步" }
                    }
                }
                let history = try await kb09.read(version: version, model: kbModel) { self.status = "正在同步 \(self.kbModel) · " + $0 }
                let batch = await Task.detached(priority: .utility) { history.decode(deviceID: id, name: name) }.value
                guard !Task.isCancelled, connected?.identifier == id else { return }
                kbMonitors = history.monitors
                status = "已连接 · \(kbModel)"
                var failures: [String] = []
                if !batch.sleep.isEmpty {
                    do { try saveQCBandSleep(batch.sleep) } catch { failures.append("睡眠") }
                }
                if !batch.vitals.isEmpty {
                    do { try saveQCBandVitals(batch.vitals) } catch { failures.append("体征") }
                }
                if !batch.days.isEmpty {
                    do { try saveDeviceSteps(batch.days) } catch { failures.append("步数") }
                }
                kb09Summary = failures.isEmpty ? batch.summary : "未能保存：" + failures.joined(separator: "、")
                #if DEBUG
                print("\(kbModel): accepted heart=\(batch.vitals.filter { $0.kind == .heart }.count), oxygen=\(batch.vitals.filter { $0.kind == .oxygen }.count)")
                print("\(kbModel): sync complete, sleep=\(!batch.sleep.isEmpty), vitals=\(!batch.vitals.isEmpty), steps=\(!batch.days.isEmpty), errors=\(failures + batch.issues)")
                #endif
            } catch {
                guard !Task.isCancelled else { return }
                status = error.localizedDescription
            }
        }
        #endif
    }

    var canReadQCBand: Bool {
        #if DEBUG
        if let model = QCBandSleep.testConnection, connectedName == model + " · 界面测试" { return true }
        #endif
        return connected?.state == .connected && connectedName != nil && !isInspecting && !wearableChannelDetected && !veepooChannelDetected &&
            !encryptedBandChannelDetected && STQCBandBridge.matches(services: discoveredServices)
    }

    var hkModel: String { QCBandSleep.model(connectedName) }
    var canControlHKBand: Bool { canReadQCBand && DevicePresentation.family(connectedName).isHKBand }
    var hkBandKey: String? { canControlHKBand ? qcBandDeviceKey : nil }
    var dashboardDeviceKey: String? { kb09Key ?? hkBandKey }
    var connectedDeviceID: UUID? { connectedName == nil ? nil : connected?.identifier }

    // Called by the audio clock only while an opted-in track is actually playing.
    func playbackSleep(at now: Date) -> SmartSleepStop? {
        guard let connected, connected.state == .connected, !isReadingQCBand, !isLocatingHKBand else {
            stopPlaybackWatch()
            return nil
        }
        if let started = playbackReadStarted, now.timeIntervalSince(started) > 30 {
            stopPlaybackWatch()
            nextPlaybackRead = now.addingTimeInterval(90)
            return nil
        }
        if playbackWatch == nil {
            guard now >= nextPlaybackRead, canControlHKBand else { return nil }
            releaseHKListener()
            playbackWatch = SmartSleepStop(started: now)
            playbackReadStarted = now
            let watching = qcBand.watchSleep(peripheral: connected) { [weak self] event, value in
                guard let self, self.playbackWatch != nil else { return }
                if event == .ready || event == .refresh {
                    if event == .ready { self.playbackReadStarted = nil }
                    if event == .refresh && self.nextPlaybackRead.timeIntervalSinceNow <= 75 { self.hkSleepChanged() }
                    // Some firmware echoes a sleep-update event in response to a read.
                    if event == .refresh && self.nextPlaybackRead.timeIntervalSinceNow > 75 { return }
                    self.readPlaybackStages(at: .now)
                } else {
                    self.playbackWatch?.receive(event, value: value, now: .now)
                }
            }
            if !watching {
                playbackWatch = nil
                playbackReadStarted = nil
                nextPlaybackRead = now.addingTimeInterval(90)
            }
        } else if now >= nextPlaybackRead {
            readPlaybackStages(at: now)
        }
        playbackWatch?.refresh(at: now)
        return playbackWatch
    }

    private func readPlaybackStages(at now: Date) {
        guard playbackReadStarted == nil, playbackWatch != nil else { return }
        playbackReadStarted = now
        nextPlaybackRead = now.addingTimeInterval(90)
        qcBand.readPlaybackSleep { [weak self] nights in
            guard let self, self.playbackWatch != nil else { return }
            self.playbackReadStarted = nil
            let received = Date.now
            let segments = nights.flatMap { QCBandSleep.playbackSegments($0, now: received) }
            self.playbackWatch?.evaluate(segments, now: received)
            #if DEBUG
            print("SmartStop queryCompleted=\(segments != nil)")
            #endif
        }
    }

    func stopPlaybackWatch(resume: Bool = true) {
        if playbackWatch != nil {
            qcBand.cancel()
            #if DEBUG
            print("SmartStop released")
            #endif
        }
        playbackWatch = nil
        playbackReadStarted = nil
        nextPlaybackRead = .distantPast
        if resume && !isReadingQCBand && !isLocatingHKBand && connectingID == nil && !hkWatching {
            scheduleHKRefresh()
        }
    }

    func locateHKBand() {
        guard canControlHKBand, !isLocatingHKBand, !isReadingQCBand, let peripheral = connected else { return }
        isLocatingHKBand = true
        releaseHKListener()
        stopPlaybackWatch()
        hkBandLocationMessage = nil
        qcBand.locate(peripheral: peripheral) { [weak self] sent in
            guard let self, self.connected === peripheral else { return }
            self.isLocatingHKBand = false
            self.scheduleHKRefresh()
            self.hkBandLocationMessage = sent ? "已发送查找指令，请留意手环震动" : "未收到查找确认，请靠近手环后重试"
        }
    }

    func measureHKBand() {
        guard canControlHKBand, !isLocatingHKBand, !isReadingQCBand, let peripheral = connected,
              let name = connectedName, let saveQCBandVitals else { return }
        isReadingQCBand = true
        releaseHKListener()
        stopPlaybackWatch()
        hkBandMeasurementMessage = nil
        hkBandLocationMessage = nil
        qcBandSummary = nil
        var messages: [String] = []
        var sequence: [(VitalKind, STQCMeasurement)] = [(.heart, .heart), (.oxygen, .oxygen), (.stress, .stress)]
        func readNext() {
            let (kind, command) = sequence.removeFirst()
            hkBandMeasuring = kind
            qcBand.measure(peripheral: peripheral, kind: command) { [weak self] value, error in
                guard let self, self.connected === peripheral, self.hkBandMeasuring == kind else { return }
                #if DEBUG
                print("HKSync measure=\(kind.rawValue) returned=\(value != nil) error=\(error)")
                #endif
                if let value, QCBandSleep.accepts(kind, value.doubleValue) {
                    let key = WearableVital.deviceKey(peripheral.identifier.uuidString)
                    let point = WearableVital(device: key, deviceLabel: name + " · " + key.prefix(6),
                        date: .now, kind: kind, value: value.doubleValue, origin: QCBandSleep.model(name) + " · 佩戴测量")
                    do { try saveQCBandVitals([point]); messages.append(kind.title + "已保存") }
                    catch { messages.append(kind.title + "保存失败") }
                } else {
                    let reason: String = switch error {
                    case -100: "测量超时，请重试"
                    case -1: "启动失败"
                    case -2: "结束指令失败"
                    case -3: "未测到，请贴合佩戴"
                    case -4: "需要校准"
                    default: "未取得有效读数"
                    }
                    messages.append(kind.title + reason)
                }
                if !sequence.isEmpty && error != -100 {
                    readNext()
                } else {
                    self.isReadingQCBand = false
                    self.hkBandMeasuring = nil
                    self.hkBandMeasurementMessage = messages.joined(separator: " · ")
                    self.scheduleHKRefresh()
                }
            }
        }
        readNext()
    }

    func syncQCBandIfNeeded() {
        if !didStartQCBandOnConnection { syncQCBand() }
    }

    func syncQCBand() {
        guard canReadQCBand, !isReadingQCBand, !isLocatingHKBand, let peripheral = connected, let name = connectedName,
              let saveQCBandSleep, let saveQCBandVitals else { return }
        isReadingQCBand = true
        releaseHKListener()
        stopPlaybackWatch()
        didStartQCBandOnConnection = true
        hkNextRead = Date.now.addingTimeInterval(300)
        qcBandSummary = nil
        hkBandMeasurementMessage = nil
        hkBandLocationMessage = nil
        guard canControlHKBand else {
            readQCHistory(peripheral, name: name, saveQCBandSleep: saveQCBandSleep, saveQCBandVitals: saveQCBandVitals)
            return
        }
        if battery == nil { batteryState = .waiting }
        qcBand.readBattery(peripheral: peripheral) { [weak self] level, charging in
            guard let self, self.connected === peripheral, self.isReadingQCBand else { return }
            if let level {
                self.battery = level.intValue
                self.batteryState = .received
                self.hkBandCharging = charging
            } else if self.battery == nil {
                self.batteryState = .failed("手环暂未返回电量")
            }
            self.readQCHistory(peripheral, name: name, saveQCBandSleep: saveQCBandSleep, saveQCBandVitals: saveQCBandVitals)
        }
    }

    private func readQCHistory(_ peripheral: CBPeripheral, name: String,
                               saveQCBandSleep: @escaping ([SleepPayload]) throws -> Void,
                               saveQCBandVitals: @escaping ([WearableVital]) throws -> Void) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        qcBand.read(peripheral: peripheral) { [weak self] rows, error in
            guard let self, self.connected === peripheral else { return }
            let sleep = rows.map {
                QCBandSleep.importResult($0, deviceID: peripheral.identifier, name: name, timeZone: calendar.timeZone)
            } ?? .failure(.transfer(error ?? "手环睡眠读取失败，请重试。"))
            switch sleep {
            case .success(let records):
                do {
                    try saveQCBandSleep(records)
                    #if DEBUG
                    print("HKSync model=\(self.hkModel) sleepRecords=\(records.count)")
                    #endif
                    self.qcBandSummary = "已同步 \(records.count) 段睡眠"
                } catch {
                    self.qcBandSummary = "睡眠记录未能保存"
                }
            case .failure(let error):
                #if DEBUG
                print("HKSync sleep failure=\(error.localizedDescription)")
                #endif
                self.qcBandSummary = error.localizedDescription
            }
            self.qcBand.readVitals(peripheral: peripheral, hkBand: DevicePresentation.family(name).isHKBand) { [weak self] rows, issues in
                guard let self, self.connected === peripheral else { return }
                self.isReadingQCBand = false
                self.hkIgnoreReportsUntil = Date.now.addingTimeInterval(10)
                self.scheduleHKRefresh()
                let samples = QCBandSleep.decodeVitals(rows, deviceID: peripheral.identifier, name: name, calendar: calendar)
                let days = QCBandSleep.stepDays(rows, deviceID: peripheral.identifier, name: name, timeZone: calendar.timeZone)
                #if DEBUG
                print("HKSync model=\(self.hkModel) battery=\(self.battery != nil) stepDays=\(days.count) vitals=\(Dictionary(grouping: samples, by: \.kind).mapValues(\.count)) issues=\(issues.count)")
                #endif
                var failures = issues
                if !days.isEmpty {
                    do {
                        guard let save = self.saveDeviceSteps else { throw CancellationError() }
                        try save(days)
                    } catch { failures.append("步数保存") }
                }
                if !samples.isEmpty {
                    do { try saveQCBandVitals(samples) }
                    catch { failures.append("体征保存") }
                }
                if !failures.isEmpty {
                    self.qcBandSummary = [self.qcBandSummary, "未完成：" + failures.joined(separator: "、")].compactMap { $0 }.joined(separator: "\n")
                }
            }
        }
    }

    func cancelQCBandRead(resume: Bool = true) {
        if isReadingQCBand {
            defer { if resume { scheduleHKRefresh() } }
            qcBand.cancel()
            if hkBandMeasuring != nil {
                hkBandMeasuring = nil
                hkBandMeasurementMessage = "已停止测量"
                isReadingQCBand = false
                return
            }
            if batteryState == .waiting { batteryState = .unchecked }
            isReadingQCBand = false
            qcBandSummary = [qcBandSummary, "已取消剩余读取"].compactMap { $0 }.joined(separator: "\n")
        }
    }

    var qcBandDeviceKey: String? {
        #if DEBUG
        if let model = QCBandSleep.testConnection, connectedName == model + " · 界面测试" {
            return WearableVital.deviceKey("ui-testing-" + model.lowercased())
        }
        #endif
        guard canReadQCBand, let connected else { return nil }
        return WearableVital.deviceKey(connected.identifier.uuidString)
    }

    var encryptedBandTarget: (id: UUID, name: String)? {
        guard encryptedBandChannelDetected, let connected, let connectedName else { return nil }
        return (connected.identifier, connectedName)
    }

    /// Hand off to a dedicated encrypted session only after the scanner releases its connection.
    func startEncryptedBandSync() {
        guard !isInspecting, !isHandingOff, !encryptedBand.isBusy,
              let target = encryptedBandTarget, let peripheral = connected,
              encryptedBand.hasCredential(target.id) else { return }
        isHandingOff = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.isHandingOff = false }
            self.disconnect()
            for _ in 0..<40 {
                if peripheral.state == .disconnected {
                    self.encryptedBand.sync(id: target.id, name: target.name)
                    return
                }
                do { try await Task.sleep(for: .milliseconds(100)) }
                catch { return }
            }
            self.encryptedBand.fail("原连接尚未释放，请重新连接设备。")
        }
    }

    func releaseForVendorSync() async throws -> CBPeripheral {
        guard let peripheral = connected, peripheral.state == .connected, veepooChannelDetected,
              !isHandingOff else { throw VeepooImportError.failure("请先连接戒指并完成服务检查。") }
        isHandingOff = true
        defer { isHandingOff = false }
        disconnect()
        for _ in 0..<30 {
            try Task.checkCancellation()
            if peripheral.state == .disconnected { return peripheral }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw VeepooImportError.failure("原连接未能及时释放，请重新连接戒指再试。")
    }
}

extension RingScanner: @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            status = "蓝牙已开启"
            if pendingReconnect != nil { reconnectIfReady() }
            else { beginScanIfReady(); resumeAutomaticConnection() }
        case .poweredOff: disconnect(userInitiated: false); status = "蓝牙已关闭，请在系统设置中开启"
        case .unauthorized: disconnect(userInitiated: false); status = "蓝牙未授权，请在设置中允许访问"
        case .unsupported: disconnect(userInitiated: false); status = "当前设备不支持蓝牙扫描"
        case .resetting: disconnect(userInitiated: false); status = "蓝牙正在重置，请稍后重试"
        case .unknown: status = "正在检查蓝牙状态…"
        @unknown default: status = "暂时无法使用蓝牙"
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard isScanning else { return }
        if let saved = pendingReconnect {
            guard saved.id == peripheral.identifier, peripheral.state != .disconnecting else { return }
            pendingReconnect = nil
            connectDevice(NearbyRing(peripheral: peripheral, name: saved.name, rssi: RSSI.intValue), automatically: false)
            return
        }
        let name = DevicePresentation.bluetoothName(
            advertised: advertisementData[CBAdvertisementDataLocalNameKey] as? String,
            peripheral: peripheral.name,
            previous: devices.first(where: { $0.id == peripheral.identifier })?.name,
            id: peripheral.identifier)
        let automaticallyConnect = isAutomaticScan && canAutomaticallyConnect &&
            automaticConnection.accepts(id: peripheral.identifier, remembered: rememberedDevices)
        if isAutomaticScan && !automaticallyConnect { return }
        let saved = automaticallyConnect ? automaticConnection.preferred(in: rememberedDevices) : nil
        let device = NearbyRing(peripheral: peripheral, name: saved?.name ?? name, rssi: RSSI.intValue)
        if let index = devices.firstIndex(where: { $0.id == device.id }) { devices[index] = device }
        else { devices.append(device) }
        devices.sort { $0.rssi > $1.rssi }
        if automaticallyConnect {
            connectDevice(device, automatically: true)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard connected?.identifier == peripheral.identifier else { central.cancelPeripheralConnection(peripheral); return }
        connectionTimeout?.cancel()
        if DevicePresentation.family(selectedName).isHKBand {
            guard connectingID == peripheral.identifier else { return }
            cachedReconnect = nil
            peripheral.delegate = self
            inspectDevice()
            return
        }
        cachedReconnect = nil
        if !isAutomaticConnection { automaticConnection.resume() }
        connectingID = nil
        isAutomaticConnection = false
        automaticConnection.succeeded(peripheral.identifier)
        connectedName = selectedName ?? DevicePresentation.bluetoothName(advertised: nil, peripheral: peripheral.name, id: peripheral.identifier)
        if let name = connectedName, BIOAutoConnectionPolicy.recognizes(name) {
            let previous = rememberedDevices.first { $0.id == peripheral.identifier }
            rememberedDevices.removeAll { $0.id == peripheral.identifier }
            rememberedDevices.insert(RememberedDevice(id: peripheral.identifier, name: name, lastConnected: .now,
                verifiedRing: previous?.verifiedRing, verifiedWearable: previous?.verifiedWearable, verifiedConnection: true), at: 0)
            rememberedStorage.save(rememberedDevices)
        }
        peripheral.delegate = self
        inspectDevice()
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard connected?.identifier == peripheral.identifier else { return }
        if handleLostPairing(error) { return }
        connectionTimeout?.cancel()
        let saved = cachedReconnect
        cachedReconnect = nil
        connected = nil
        connectingID = nil
        selectedName = nil
        isAutomaticConnection = false
        if let saved { searchForSavedDevice(saved); return }
        status = "连接失败：\(error?.localizedDescription ?? "请重试")"
        let delay = automaticConnection.failed(peripheral.identifier)
        scheduleAutomaticConnection(after: delay)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard connected?.identifier == peripheral.identifier else { return }
        if handleLostPairing(error) { return }
        let saved = cachedReconnect
        disconnect(userInitiated: false)
        if let saved { searchForSavedDevice(saved); return }
        status = error.map { "连接已中断：\($0.localizedDescription)" } ?? "已断开连接"
        let delay = automaticConnection.failed(peripheral.identifier)
        scheduleAutomaticConnection(after: delay)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard connected?.identifier == peripheral.identifier else { return }
        if let error {
            recordError("发现服务失败：\(error.localizedDescription)")
            let failure = BLEReadState.failed("服务读取失败，见设备诊断")
            batteryState = failure; modelState = failure; heartRateState = failure
            isInspecting = false
            if DevicePresentation.family(selectedName).isHKBand {
                failBandSetup("手环服务检查失败，未完成绑定")
                return
            }
            status = "已连接 · 服务检查失败"
            return
        }
        discoveredServices = (peripheral.services ?? []).map { $0.uuid.uuidString }.sorted()
        pendingServices = Set(discoveredServices)
        for service in peripheral.services ?? [] {
            peripheral.discoverCharacteristics(nil, for: service)
        }
        finishInspectionIfReady()
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard connected?.identifier == peripheral.identifier else { return }
        defer { pendingServices.remove(service.uuid.uuidString); finishInspectionIfReady() }
        if let error {
            recordError("服务 \(service.uuid.uuidString)：\(error.localizedDescription)")
            let failure = BLEReadState.failed("特征检查失败，见设备诊断")
            switch service.uuid.uuidString {
            case "180F": batteryState = failure
            case "180A": modelState = failure
            case "180D": heartRateState = failure
            default: break
            }
            return
        }
        discoveredCharacteristics[service.uuid.uuidString] = (service.characteristics ?? []).map { characteristic in
            let properties = characteristic.properties
            var flags: [String] = []
            if properties.contains(.read) { flags.append("可读") }
            if properties.contains(.notify) { flags.append("通知") }
            if properties.contains(.indicate) { flags.append("指示") }
            if properties.contains(.write) || properties.contains(.writeWithoutResponse) { flags.append("可写") }
            return "\(characteristic.uuid.uuidString) · \(flags.joined(separator: "、"))"
        }.sorted()
        if service.uuid.uuidString == VeepooGatt.service {
            let values = service.characteristics ?? []
            veepooChannelDetected = !wearableChannelDetected && values.contains { $0.uuid.uuidString == VeepooGatt.notify && $0.properties.contains(.notify) }
                && values.contains { $0.uuid.uuidString == VeepooGatt.write && ($0.properties.contains(.write) || $0.properties.contains(.writeWithoutResponse)) }
        }
        if service.uuid.uuidString == WearableGatt.service {
            wearableNotify = service.characteristics?.first { $0.uuid.uuidString == WearableGatt.notify && ($0.properties.contains(.notify) || $0.properties.contains(.indicate)) }
            wearableWriter = service.characteristics?.first { $0.uuid.uuidString == WearableGatt.write && ($0.properties.contains(.write) || $0.properties.contains(.writeWithoutResponse)) }
            wearableChannelDetected = wearableNotify != nil && wearableWriter != nil
            if wearableChannelDetected { veepooChannelDetected = false }
        }
        if service.uuid == STBandBandLink.fe95 {
            let values = service.characteristics ?? []
            let notify = values.contains { $0.uuid == STBandBandLink.rxUUID && ($0.properties.contains(.notify) || $0.properties.contains(.indicate)) }
            let write = values.contains { $0.uuid == STBandBandLink.txUUID && ($0.properties.contains(.write) || $0.properties.contains(.writeWithoutResponse)) }
            encryptedBandChannelDetected = notify && write
            if encryptedBandChannelDetected { veepooChannelDetected = false; wearableChannelDetected = false }
        }
        for characteristic in service.characteristics ?? [] {
            let canRead = BLEStandardAccess.canRead(service: service.uuid.uuidString, characteristic: characteristic.uuid.uuidString)
            guard canRead else { continue }
            if characteristic.properties.contains(.read) {
                setState(.waiting, characteristic: characteristic)
                peripheral.readValue(for: characteristic)
            }
            if BLEStandardAccess.canSubscribe(service: service.uuid.uuidString, characteristic: characteristic.uuid.uuidString),
               characteristic.properties.contains(.notify) || characteristic.properties.contains(.indicate) {
                if characteristic.uuid.uuidString == "2A37" { supportsHeartRate = true }
                setState(.waiting, characteristic: characteristic)
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard connected?.identifier == peripheral.identifier else { return }
        if characteristic.service?.uuid.uuidString == WearableGatt.service, characteristic.uuid.uuidString == WearableGatt.notify {
            if let error { wearable.fail("接收失败：\(error.localizedDescription)") }
            else if let data = characteristic.value { wearable.receive(data) }
            return
        }
        guard
              BLEStandardAccess.canRead(service: characteristic.service?.uuid.uuidString ?? "", characteristic: characteristic.uuid.uuidString) else { return }
        if let error {
            recordError("\(characteristic.uuid.uuidString)：\(error.localizedDescription)")
            setState(.failed("读取失败，见设备诊断"), characteristic: characteristic)
            return
        }
        guard let value = characteristic.value else { setState(.failed("设备返回空数据"), characteristic: characteristic); return }
        switch characteristic.uuid.uuidString {
        case "2A19":
            guard let first = value.first, first <= 100 else { setState(.failed("设备电量格式无法识别"), characteristic: characteristic); return }
            battery = Int(first)
        case "2A24":
            guard let model = String(data: value, encoding: .utf8), !model.isEmpty else { setState(.failed("设备型号格式无法识别"), characteristic: characteristic); return }
            modelNumber = DevicePresentation.name(model)
        case "2A37":
            guard let rate = StandardHeartRate.decode(value) else { setState(.failed("心率数据无效或格式不兼容"), characteristic: characteristic); return }
            liveHeartRate = rate
            latestVitals = [makeVital(.heart, value: Double(rate), peripheral: peripheral)]
        case "2A35", "2A5E", "2A5F":
            latestVitals = StandardVitalDecoder.decode(value, characteristic: characteristic.uuid.uuidString).map {
                makeVital($0.0, value: $0.1, peripheral: peripheral)
            }
            if latestVitals.isEmpty { recordError("设备未返回可验证的血氧或血压测量值。") }
        default: return
        }
        setState(.received, characteristic: characteristic)
    }

    private func makeVital(_ kind: VitalKind, value: Double, peripheral: CBPeripheral) -> WearableVital {
        let key = WearableVital.deviceKey(peripheral.identifier.uuidString)
        return WearableVital(device: key, deviceLabel: "\(connectedName ?? "戒指") · \(key.prefix(6))", date: .now,
                             kind: kind, value: value, origin: "蓝牙接收时间")
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard connected?.identifier == peripheral.identifier else { return }
        if characteristic.service?.uuid.uuidString == WearableGatt.service, characteristic.uuid.uuidString == WearableGatt.notify {
            if let error { wearable.fail("数据接收失败：\(error.localizedDescription)") }
            else if characteristic.isNotifying, let wearableWriter { wearable.start(peripheral: peripheral, writer: wearableWriter) }
            else { wearable.fail("设备未开启数据接收") }
            return
        }
        guard
              BLEStandardAccess.canSubscribe(service: characteristic.service?.uuid.uuidString ?? "", characteristic: characteristic.uuid.uuidString) else { return }
        if let error {
            recordError("\(characteristic.uuid.uuidString) 通知订阅失败：\(error.localizedDescription)")
            if characteristic.uuid.uuidString == "2A37", liveHeartRate == nil { heartRateState = .failed("心率订阅失败，见设备诊断") }
        } else if characteristic.uuid.uuidString == "2A37", !characteristic.isNotifying, liveHeartRate == nil {
            heartRateState = .failed("设备没有开启心率通知")
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard connected?.identifier == peripheral.identifier, characteristic === wearableWriter else { return }
        wearable.didWrite(error: error)
    }

    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        guard connected?.identifier == peripheral.identifier else { return }
        inspectionTimeout?.cancel()
        isInspecting = false
        inspectDevice()
    }
}

enum StandardHeartRate {
    static func decode(_ data: Data) -> Int? {
        let bytes = Array(data)
        guard bytes.count >= 2 else { return nil }
        let value: Int
        if bytes[0] & 1 == 0 { value = Int(bytes[1]) }
        else {
            guard bytes.count >= 3 else { return nil }
            value = Int(bytes[1]) | Int(bytes[2]) << 8
        }
        return (20...250).contains(value) ? value : nil
    }
}

// Device-specific SDKs/protocols can map their history to validated local payloads.
protocol WearableSleepAdapter {
    var providerName: String { get }
    func fetchSleep(since: Date) async throws -> [SleepPayload]
}
