import Foundation

enum KB09Measurement: String, CaseIterable, Identifiable {
    case heart, oxygen, hrv, stress, respiration, skin
    var id: Self { self }
    var kind: VitalKind? { VitalKind(rawValue: rawValue) }
    var title: String { kind?.title ?? "皮温" }
    var unit: String {
        switch self {
        case .skin: "℃"
        case .hrv: "毫秒"
        case .stress: ""
        default: kind?.unit ?? ""
        }
    }
    func accepts(_ value: Double) -> Bool {
        let range: ClosedRange<Double>
        switch self {
        case .heart: range = 30...220
        case .hrv: range = 1...250
        case .oxygen: range = 50...100
        case .stress: range = 1...100
        case .respiration: range = 1...60
        case .skin: range = 20...45
        }
        return value.isFinite && range.contains(value)
    }
}

#if canImport(HwBluetoothSDK)
import HwBluetoothSDK

/// HwBluetoothSDK owns its own central. Never pass it peripherals from RingScanner's central.
@MainActor final class KB09Client {
    private let sdk = HwBluetoothSDK.sharedInstance()
    private let center: HwBluetoothCenter = .sharedInstance()
    private var cancelRequest: (() -> Void)?
    private var requestID: UUID?
    private var target: UUID?
    private var cleanupMeasurement: (() -> Void)?
    var disconnected: (() -> Void)?

    enum Failure: String, LocalizedError {
        case bluetooth = "KB09 蓝牙尚未就绪，请重新连接"
        case notFound = "未找到所选 KB09，请靠近手环后重试"
        case connection = "KB09 连接失败，请检查手环是否正连接其他 App"
        case binding = "KB09 未完成绑定，请在手环上确认后重试"
        case upgrade = "KB09 正在升级，请先完成设备升级"
        case timeout = "KB09 等待超时，请重新连接"
        case unavailable = "KB09 未返回有效数据"
        case sdk = "安装包缺少 KB09 数据接口，请更新 App"
        case wear = "请贴合佩戴 KB09 后重试"
        case unsupported = "KB09 暂未开放此项测量"
        case noReading = "未收到有效读数，请贴合佩戴后重试"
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
        stopMeasurement()
        target = nil
        requestID = nil
        cancelRequest?()
        cancelRequest = nil
        sdk.stopScan()
        if sdk.connected() || sdk.connecting() { sdk.disconnect { _ in } }
    }

    func stopMeasurement() {
        guard let cleanupMeasurement else { return }
        self.cleanupMeasurement = nil
        cleanupMeasurement()
        requestID = nil
        cancelRequest?()
        cancelRequest = nil
    }

    func measure(_ metric: KB09Measurement) async throws -> Double {
        let type: HwMonitorDataType
        switch metric {
        case .heart: type = .heartRate
        case .hrv: type = .HRV
        case .oxygen: type = .spO2
        case .stress: type = .stress
        case .respiration: type = .respiratoryRate
        case .skin: type = .skinTemperature
        }
        let started = Date.now
        defer { if !Task.isCancelled { stopMeasurement() } }
        do {
            return try await request(seconds: 60) { done in
                var removals: [() -> Void] = []
                let receive: (Double) -> Void = { value in
                    if metric.accepts(value) { done(value, nil) }
                }
                let integer: HwIntValueChangedCallback = { receive(Double($0)) }
                switch metric {
                case .heart:
                    sdk.addHeartrateValueChangedListener(integer)
                    let timed: HwTimedHeartRateCallback = { value, ms, _ in
                        if Double(ms)/1000 >= started.timeIntervalSince1970 - 5 { receive(Double(value)) }
                    }
                    sdk.addTimedHeartRateListener(timed)
                    removals.append { [sdk] in
                        sdk.removeHeartrateValueChangedListener(integer)
                        sdk.removeTimedHeartRateListener(timed)
                    }
                case .oxygen:
                    let spo2: HwSpo2ValueChangedCallback = { value, _ in receive(Double(value)) }
                    sdk.addSpo2ValueChangedListener(spo2)
                    removals.append { [sdk] in sdk.removeSpo2ValueChangedListener(spo2) }
                case .hrv:
                    sdk.addRealtimeHRVUpdateListener(integer)
                    removals.append { [sdk] in sdk.removeRealtimeHRVUpdateListener(integer) }
                case .stress:
                    sdk.addStressValueChangedListener(integer)
                    removals.append { [sdk] in sdk.removeStressValueChangedListener(integer) }
                case .respiration:
                    sdk.addRealtimeRPMUpdateListener(integer)
                    removals.append { [sdk] in sdk.removeRealtimeRPMUpdateListener(integer) }
                case .skin:
                    let temperature: HwFloatValueChangedCallback = { receive(Double($0)) }
                    sdk.addRealtimeSkinTemperatureUpdateListener(temperature)
                    removals.append { [sdk] in sdk.removeRealtimeSkinTemperatureUpdateListener(temperature) }
                }
                let timed: HwTimedMeasureCallback = { received, value, ms in
                    if received == type, Double(ms)/1000 >= started.timeIntervalSince1970 - 5 { receive(value) }
                }
                let notWorn: HwNotProperlyWornCallback = { done(nil, Failure.wear) }
                sdk.addTimedMeasureListener(timed)
                sdk.addNotProperlyWornCallback(notWorn)
                cleanupMeasurement = { [sdk] in
                    removals.forEach { $0() }
                    sdk.removeTimedMeasureListener(timed)
                    sdk.removeNotProperlyWornCallback(notWorn)
                    if sdk.connected() { sdk.stopMonitoring(with: type, callback: nil) }
                }
                sdk.startMonitoring(with: type) { success, error in
                    if !success || error != nil { done(nil, Failure.unsupported) }
                }
            }
        } catch Failure.timeout { throw Failure.noReading }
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

    func read(version: Int, progress: (String) -> Void) async throws -> KB09History {
        var data = KB09History()
        func optional<T>(_ label: String, _ send: (@escaping ([T]?, Error?) -> Void) -> Void) async throws -> [T] {
            try Task.checkCancellation()
            progress(label)
            do {
                let values = try await rows(send)
                #if DEBUG
                print("KB09: \(label) rows=\(values.count)")
                #endif
                return values
            }
            catch {
                try Task.checkCancellation()
                guard sdk.connected() else { throw Failure.connection }
                #if DEBUG
                print("KB09: \(label) error=\((error as NSError).code)")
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
                    if !points.isEmpty { nights = HwSleep.fromSleepPoints(points) }
                }
                if heart.isEmpty { heart = try await optional("心率历史") { center.getHeartRateBigData(callback: $0) } }
                if steps.isEmpty { steps = try await optional("活动记录") { center.getSportDetailBigData(callback: $0) } }
                continue
            }
            guard nights.isEmpty || heart.isEmpty || steps.isEmpty else { continue }
            let counts: Counts? = try? await request { done in
                sdk.getHealthDataCount { a, s, h, f, error in done((a, s, h, f), error) }
            }
            guard let counts else { continue }
            #if DEBUG
            print("KB09: legacy counts \(counts)")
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
            if let newest { heart.append(newest) }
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
        let temperature: [HwTemperature] = try await optional("体温") { center.getBodyTemperatureBigData(callback: $0) }
        for row in temperature { data.readings.append((row.time, .temperature, Double(row.temperature))) }
        let pressures: [HwBloodPressure] = try await optional("血压") { sdk.getBpsWithCallback($0) }
        for row in pressures where row.systolic > row.diastolic {
            data.readings.append((row.time, .systolic, Double(row.systolic)))
            data.readings.append((row.time, .diastolic, Double(row.diastolic)))
        }
        return data
    }
}
#endif
