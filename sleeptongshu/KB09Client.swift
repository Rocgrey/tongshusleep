import Foundation

#if canImport(HwBluetoothSDK)
import HwBluetoothSDK

/// HwBluetoothSDK owns its own central. Never pass it peripherals from RingScanner's central.
@MainActor final class KB09Client {
    private let sdk = HwBluetoothSDK.sharedInstance()
    private let center: HwBluetoothCenter = .sharedInstance()
    private var cancelRequest: (() -> Void)?
    private var requestID: UUID?
    private var target: UUID?
    var disconnected: (() -> Void)?

    enum Failure: String, LocalizedError {
        case bluetooth = "手环 蓝牙尚未就绪，请重新连接"
        case notFound = "未找到所选手环，请靠近手环后重试"
        case connection = "手环 连接失败，请检查手环是否正连接其他 App"
        case binding = "手环 未完成绑定，请在手环上确认后重试"
        case upgrade = "手环 正在升级，请先完成设备升级"
        case timeout = "手环 等待超时，请重新连接"
        case unavailable = "手环 未返回有效数据"
        case sdk = "安装包缺少 KB 系列 数据接口，请更新 App"
        var errorDescription: String? { rawValue }
    }

    init() {
        sdk.initSDK()
        sdk.addBluetoothConnectionStateChangedCallback { [weak self] state in
            guard state == .disconnected else { return }
            DispatchQueue.main.async {
                guard let self, self.target != nil, !self.sdk.connected() else { return }
                self.disconnected?()
            }
        }
    }

    // A late callback from a cancelled read must not resume a later request or a different watch.
    private func request<T>(seconds: Int = 30, _ send: (@escaping (T?, Error?) -> Void) -> Void) async throws -> T {
        try Task.checkCancellation()
        guard requestID == nil else { throw Failure.unavailable }
        if let target, sdk.connectedDevice()?.peripheral?.identifier != target { throw Failure.connection }
        let id = UUID()
        requestID = id
        return try await withCheckedThrowingContinuation { continuation in
            let timer = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
                guard let self, self.requestID == id else { return }
                self.requestID = nil
                self.cancelRequest = nil
                continuation.resume(throwing: Failure.timeout)
            }
            cancelRequest = {
                timer.cancel()
                continuation.resume(throwing: CancellationError())
            }
            send { [weak self] value, error in
                DispatchQueue.main.async {
                    guard let self, self.requestID == id else { return }
                    timer.cancel()
                    self.requestID = nil
                    self.cancelRequest = nil
                    if let error { continuation.resume(throwing: error) }
                    else if let value { continuation.resume(returning: value) }
                    else { continuation.resume(throwing: Failure.unavailable) }
                }
            }
        }
    }

    func disconnect() {
        target = nil
        requestID = nil
        cancelRequest?()
        cancelRequest = nil
        sdk.stopScan()
        if sdk.connected() || sdk.connecting() { sdk.disconnect { _ in } }
    }

    func connect(id: UUID) async throws {
        guard center.responds(to: NSSelectorFromString("getDeviceInfoWithCallback:")),
              center.responds(to: NSSelectorFromString("getSleepBigDataWithCallback:")),
              center.responds(to: NSSelectorFromString("getActivityNumWithCallback:")) else { throw Failure.sdk }
        for _ in 0..<40 where !sdk.powerOn() { try await Task.sleep(for: .milliseconds(100)) }
        try Task.checkCancellation()
        guard sdk.powerOn() else { throw Failure.bluetooth }
        let device: HwBluetoothDevice
        if let saved = sdk.getPhoneConnectedDevices()?.first(where: { $0.peripheral?.identifier == id }) {
            device = saved
        } else {
            device = try await request(seconds: 14) { finish in
                sdk.scan(callback: { list, error in
                    if let error { finish(nil, error) }
                    else if let match = list?.first(where: { $0.peripheral?.identifier == id }) { finish(match, nil) }
                }, stopAfter: 12, stopCallback: { finish(nil, Failure.notFound) })
            }
            sdk.stopScan()
        }
        let _: Bool = try await request(seconds: 24) { finish in
            sdk.connect(with: device, timeout: 20) { error in finish(error == nil, error) }
        }
        try Task.checkCancellation()
        guard sdk.connected(), sdk.connectedDevice()?.peripheral?.identifier == id else { throw Failure.connection }
        target = id
    }

    func prepare(bind: Bool, battery: (Int) -> Void) async throws -> (needsBinding: Bool, version: Int) {
        let info: HwDeviceInfo? = try? await request { done in sdk.getDeviceInfo { done($0, $1) } }
        let level: Int? = try? await request { done in sdk.getBatteryWithCallback { done($0, $1) } }
        try Task.checkCancellation()
        if let value = level ?? info?.battery, (0...100).contains(value) { battery(value) }
        let state: HwBindState? = try? await request { done in sdk.getBindState { done($0, $1) } }
        let binding = state ?? info?.bindState
        if binding == .ota { throw Failure.upgrade }
        if binding == HwBindState.none {
            guard bind else { return (true, info?.protocolVersion ?? 0) }
            do {
                let started: Bool = try await request(seconds: 60) { done in sdk.startBindDevice { done($0, $1) } }
                guard started else { throw Failure.binding }
                let synced: Bool = try await request { done in
                    sdk.setDeviceTime(Date(), is24H: true) { done($0, $1) }
                }
                guard synced else { throw Failure.binding }
                let ended: Bool = try await request { done in sdk.endBindDevice { done($0, $1) } }
                guard ended else { throw Failure.binding }
            } catch { throw Failure.binding }
        }
        return (false, info?.protocolVersion ?? 0)
    }

    private func rows<T>(_ send: (@escaping ([T]?, Error?) -> Void) -> Void) async throws -> [T] {
        try await request { done in send { values, error in done(values ?? [], error) } }
    }

    private func monitorState(_ monitor: KBMonitor) async throws -> Bool {
        switch monitor {
        case .heart:
            let minutes: Int = try await request(seconds: 5) { done in sdk.getHeartrateMonitoringInterval { done($0, $1) } }
            guard minutes >= 0 else { throw Failure.unavailable }
            return minutes > 0
        case .oxygen: return try await request(seconds: 5) { done in sdk.getSpO2MonitorEnable { done($0, $1) } }
        case .stress: return try await request(seconds: 5) { done in sdk.getStressMonitorEnable { done($0, $1) } }
        case .hrv: return try await request(seconds: 5) { done in center.getAutoTrackHRV { done($0, $1) } }
        }
    }

    func setMonitor(_ monitor: KBMonitor, enabled: Bool) async throws -> Bool {
        let _: Bool = try await request(seconds: 10) { done in
            let callback: (Bool, Error?) -> Void = { done($0, $1) }
            switch monitor {
            case .heart: sdk.setHeartrateMonitoringInterval(enabled ? 5 : 0, callback: callback)
            case .oxygen: sdk.setSpO2MonitorEnable(enabled, callback: callback)
            case .stress: sdk.setStressMonitorEnable(enabled, callback: callback)
            case .hrv: center.setAutoHRVWithStatus(enabled ? 1 : 0, callback: callback)
            }
        }
        return try await monitorState(monitor)
    }

    func read(version: Int, model: String, progress: (String) -> Void) async throws -> KB09History {
        var data = KB09History()
        func optional<T>(_ label: String, _ send: (@escaping ([T]?, Error?) -> Void) -> Void) async throws -> [T] {
            try Task.checkCancellation()
            progress(label)
            do {
                let values = try await rows(send)
                #if DEBUG
                print("KB: \(label) rows=\(values.count)")
                #endif
                return values
            }
            catch {
                try Task.checkCancellation()
                guard sdk.connected() else { throw Failure.connection }
                #if DEBUG
                print("KB: \(label) error=\((error as NSError).code)")
                #endif
                if (error as NSError).code != 256 { data.issues.append(label) }
                return []
            }
        }
        // The vendor demo uses protocol >= 100 for JieLi. Older firmware reports record counts.
        typealias Counts = (steps: UInt, sleep: UInt, heart: UInt, combined: UInt)
        var nights: [HwSleep] = []
        var heart: [HwHeartRate] = []
        var steps: [HwActivity] = []
        for bigData in [version >= 100, version < 100] {
            if bigData {
                if nights.isEmpty {
                    let points: [HwSleepPoint] = try await optional("睡眠分期") { center.getSleepBigData(callback: $0) }
                    data.receivedSleepPoints = !points.isEmpty
                    if !points.isEmpty { nights = HwSleep.fromSleepPoints(points) }
                }
                if heart.isEmpty { heart = try await optional("心率历史") { center.getHeartRateBigData(callback: $0) } }
                if steps.isEmpty { steps = try await optional("活动记录") { center.getSportDetailBigData(callback: $0) } }
                continue
            }
            guard nights.isEmpty || heart.isEmpty || steps.isEmpty || model == "KB06" else { continue }
            let counts: Counts? = try? await request { done in
                sdk.getHealthDataCount { a, s, h, f, error in done((a, s, h, f), error) }
            }
            guard let counts else { continue }
            #if DEBUG
            print("KB: legacy counts \(counts)")
            #endif
            if nights.isEmpty, counts.sleep > 0 { nights = try await optional("睡眠") { sdk.getSleeps(counts.sleep, callback: $0) } }
            if heart.isEmpty, counts.heart > 0 { heart = try await optional("心率") { sdk.getHeartrates(counts.heart, callback: $0) } }
            if steps.isEmpty, counts.steps > 0 { steps = try await optional("步数") { sdk.getActivities(counts.steps, callback: $0) } }
            if counts.combined > 0 {
                let combined: [HwHeartrateFatigue] = try await optional("血氧与压力") {
                    sdk.getHeartrateFatigues(counts.combined, callback: $0)
                }
                for row in combined {
                    data.addLegacy(milliseconds: row.time, stress: row.stress, oxygen: row.bloodOxygen)
                }
            }
        }
        if heart.isEmpty {
            let newest: HwHeartRate? = try? await request { done in sdk.getNewestHeartrate { done($0, $1) } }
            if let newest, newest.time > 0, newest.bmp > 0 { heart.append(newest) }
        }
        data.nights = nights.map { night in
            .init(start: night.startTime, end: night.endTime,
                  points: night.sleepPoints.map { ($0.time, $0.status.rawValue) })
        }
        data.activities = steps.map { ($0.time, $0.step) }
        for row in heart { data.readings.append((row.time, .heart, Double(row.bmp))) }
        if !data.readings.contains(where: { $0.kind == .oxygen }) {
            let oxygen: [HwSpo2] = try await optional("血氧") { center.getBloodOxygenBigData(callback: $0) }
            for row in oxygen { data.readings.append((row.time, .oxygen, Double(row.spo2))) }
        }
        if !data.readings.contains(where: { $0.kind == .stress }) {
            let stress: [HwStress] = try await optional("压力") { center.getStressBigData(callback: $0) }
            for row in stress { data.readings.append((row.time, .stress, Double(row.stress))) }
        }
        let hrv: [HwHrv] = try await optional("HRV") { center.getHrvBigData(callback: $0) }
        for row in hrv { data.readings.append((row.time, .hrv, Double(row.hrv))) }
        let breaths: [HwBreaths] = try await optional("呼吸率") { center.getBreathsBigData(callback: $0) }
        for row in breaths { data.readings.append((row.time, .respiration, Double(row.rpmVal))) }
        if model == "KB06", center.responds(to: NSSelectorFromString("getSkinTemperatureBigDataWithCallback:")) {
            let skin: [HwTemperature] = try await optional("皮肤温度") { center.getSkinTemperatureBigData(callback: $0) }
            let window = KB09History.historyWindow(now: .now)
            data.skinTemperatures = skin.filter { window.contains(KB09History.seconds($0.time)) && VitalKind.temperature.accepts(Double($0.temperature)) }
                .map { ($0.time, Double($0.temperature)) }
        }
        if data.skinTemperatures.isEmpty {
            let temperature: [HwTemperature] = try await optional("体温") { center.getBodyTemperatureBigData(callback: $0) }
            for row in temperature { data.readings.append((row.time, .temperature, Double(row.temperature))) }
        }
        let pressures: [HwBloodPressure] = try await optional("血压") { sdk.getBpsWithCallback($0) }
        for row in pressures where row.systolic > row.diastolic {
            data.readings.append((row.time, .systolic, Double(row.systolic)))
            data.readings.append((row.time, .diastolic, Double(row.diastolic)))
        }
        if model == "KB06" || nights.isEmpty || heart.isEmpty {
            try Task.checkCancellation()
            progress("核对设备状态")
            let date: Date? = try? await request(seconds: 5) { done in sdk.getDeviceTime { done($0, $1) } }
            data.clockMismatch = date.map { abs($0.timeIntervalSinceNow) > 300 } ?? false
            for monitor in KBMonitor.allCases {
                try Task.checkCancellation()
                data.monitors[monitor] = try? await monitorState(monitor)
                if model != "KB06", data.monitors[monitor] == false { data.disabled.append(monitor.rawValue) }
            }
            #if DEBUG
            print("KB: clockRead=\(date != nil), mismatch=\(data.clockMismatch), monitorFlagsRead=\(data.monitors.count)")
            #endif
        }
        try Task.checkCancellation()
        return data
    }
}
#endif
