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
    private var removeListeners: (() -> Void)?
    private var liveFallbacks: [VitalKind: Task<Void, Never>] = [:]
    private var lastDatedSample: [VitalKind: Date] = [:]
    private var measurement: KB06Measurement?
    private var measurementEnded = false
    private var notWorn = false
    var disconnected: (() -> Void)?

    enum Failure: String, LocalizedError {
        case bluetooth = "手环 蓝牙尚未就绪，请重新连接"
        case notFound = "未找到所选手环，请靠近手环后重试"
        case connection = "手环 连接失败，请检查手环是否正连接其他 App"
        case clock = "校准手环时间失败，请重新连接"
        case binding = "手环 未完成绑定，请在手环上确认后重试"
        case upgrade = "手环 正在升级，请先完成设备升级"
        case timeout = "手环 等待超时，请重新连接"
        case unavailable = "手环 未返回有效数据"
        case wear = "请戴紧手环，保持静止后重试"
        case stop = "未确认停止，请重试停止测量或断开设备"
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
        if let measurement, !measurementEnded, sdk.connectedDevice()?.peripheral?.identifier == target {
            sdk.stopMonitoring(with: measurement.kind == .heart ? .heartRate : .spO2, callback: nil)
        }
        measurement = nil
        target = nil
        removeListeners?()
        removeListeners = nil
        liveFallbacks.values.forEach { $0.cancel() }
        liveFallbacks.removeAll()
        lastDatedSample.removeAll()
        requestID = nil
        cancelRequest?()
        cancelRequest = nil
        sdk.stopScan()
        if sdk.connected() || sdk.connecting() { sdk.disconnect { _ in } }
    }

    func locate() async throws -> Bool {
        guard target != nil, sdk.connected() else { throw Failure.connection }
        return try await request(seconds: 8) { done in sdk.findDevice { done($0, $1) } }
    }

    // The SDK may report a live reading twice, with and without a timestamp.
    func listenForVitals(id: UUID, receive: @escaping (KB09History.Reading, Bool) -> Void) {
        guard target == id, removeListeners == nil else { return }
        let deliver: (VitalKind, Double, Int) -> Void = { [weak self] kind, value, time in
            let received = Date.now
            DispatchQueue.main.async {
                guard let self, self.target == id, self.sdk.connectedDevice()?.peripheral?.identifier == id,
                      kind.accepts(value), time >= 0 else { return }
                if self.measurement?.kind == kind {
                    self.measurement?.receive(value: value, timestamp: Double(time), now: received)
                    return
                }
                if time > 0 {
                    let seconds = KB09History.seconds(Double(time))
                    guard seconds <= received.timeIntervalSince1970 else { return }
                    if received.timeIntervalSince1970 - seconds < 10 {
                        self.lastDatedSample[kind] = received
                        self.liveFallbacks.removeValue(forKey: kind)?.cancel()
                    }
                    receive((seconds, kind, value), false)
                    return
                }
                guard self.liveFallbacks[kind] == nil,
                      received.timeIntervalSince(self.lastDatedSample[kind] ?? .distantPast) > 2 else { return }
                self.liveFallbacks[kind] = Task { @MainActor [weak self] in
                    do { try await Task.sleep(for: .seconds(2)) } catch { return }
                    guard let self, self.target == id else { return }
                    self.liveFallbacks[kind] = nil
                    guard self.sdk.connectedDevice()?.peripheral?.identifier == id else { return }
                    receive((received.timeIntervalSince1970, kind, value), true)
                }
            }
        }
        let timed: HwTimedMeasureCallback = { type, value, time in
            if type == .heartRate { deliver(.heart, value, time) }
            if type == .spO2 { deliver(.oxygen, value, time) }
        }
        let heart: HwTimedHeartRateCallback = { value, time, _ in deliver(.heart, Double(value), time) }
        let liveHeart: HwIntValueChangedCallback = { value in deliver(.heart, Double(value), 0) }
        let oxygen: HwSpo2ValueChangedCallback = { value, time in deliver(.oxygen, Double(value), time) }
        sdk.addTimedMeasureListener(timed)
        sdk.addTimedHeartRateListener(heart)
        sdk.addHeartrateValueChangedListener(liveHeart)
        sdk.addSpo2ValueChangedListener(oxygen)
        removeListeners = { [sdk] in
            sdk.removeTimedMeasureListener(timed)
            sdk.removeTimedHeartRateListener(heart)
            sdk.removeHeartrateValueChangedListener(liveHeart)
            sdk.removeSpo2ValueChangedListener(oxygen)
        }
    }

    func measure(_ kind: VitalKind) async throws -> KB06Measurement {
        guard let target, removeListeners != nil, measurement == nil,
              kind == .heart || kind == .oxygen else { throw Failure.unavailable }
        let type: HwMonitorDataType = kind == .heart ? .heartRate : .spO2
        let session = KB06Measurement(kind: kind)
        measurement = session
        measurementEnded = false
        notWorn = false
        let wear: HwNotProperlyWornCallback = { [weak self] in
            DispatchQueue.main.async {
                guard self?.measurement?.start == session.start else { return }
                self?.notWorn = true
            }
        }
        let ended: HwMonitorStateChangedCallback = { [weak self] finished in
            guard finished == type else { return }
            DispatchQueue.main.async {
                guard self?.measurement?.start == session.start else { return }
                self?.measurementEnded = true
            }
        }
        sdk.addNotProperlyWornCallback(wear)
        sdk.addMonitorStateChangedCallback(ended)
        defer {
            sdk.removeNotProperlyWornCallback(wear)
            sdk.removeMonitorStateChangedCallback(ended)
        }
        let started: Bool? = try? await request(seconds: 10) { done in
            sdk.startMonitoring(with: type) { done($0, $1) }
        }
        try Task.checkCancellation()
        guard self.target == target else { throw Failure.connection }
        if started == false { measurement = nil; throw Failure.unavailable }
        // Keep the last valid value, not every transient update during a single measurement.
        while started == true, !measurementEnded, !notWorn, Date.now.timeIntervalSince(session.start) < 60 {
            try await Task.sleep(for: .milliseconds(200))
        }
        guard let current = measurement, current.start == session.start else { throw CancellationError() }
        if measurementEnded { measurement = nil }
        else { try await stopMeasurement() }
        if notWorn { throw Failure.wear }
        guard started == true else { throw Failure.timeout }
        return current
    }

    func stopMeasurement() async throws {
        guard let measurement else { return }
        let type: HwMonitorDataType = measurement.kind == .heart ? .heartRate : .spO2
        let stopped: Bool? = try? await request(seconds: 8) { done in
            sdk.stopMonitoring(with: type) { done($0, $1) }
        }
        try Task.checkCancellation()
        guard stopped == true || measurementEnded else { throw Failure.stop }
        self.measurement = nil
    }

    func interruptMeasurement() {
        guard measurement != nil else { return }
        requestID = nil
        cancelRequest?()
        cancelRequest = nil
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

    func prepare(battery: (Int) -> Void) async throws -> Int {
        let info: HwDeviceInfo? = try? await request { done in sdk.getDeviceInfo { done($0, $1) } }
        let level: Int? = try? await request { done in sdk.getBatteryWithCallback { done($0, $1) } }
        try Task.checkCancellation()
        if let value = level ?? info?.battery, (0...100).contains(value) { battery(value) }
        let state: HwBindState? = try? await request { done in sdk.getBindState { done($0, $1) } }
        guard let binding = state ?? info?.bindState else { throw Failure.binding }
        if binding == .ota { throw Failure.upgrade }
        guard binding == .none || binding == .done else { throw Failure.binding }
        if binding == .none {
            let started: Bool = try await request(seconds: 60) { done in sdk.startBindDevice { done($0, $1) } }
            guard started else { throw Failure.binding }
        }
        let synced: Bool = try await request(seconds: 10) { done in
            sdk.setDeviceTime(Date(), is24H: true) { done($0, $1) }
        }
        guard synced else { throw Failure.clock }
        if binding == .none {
            let ended: Bool = try await request { done in sdk.endBindDevice { done($0, $1) } }
            guard ended else { throw Failure.binding }
            let confirmed: HwBindState = try await request { done in sdk.getBindState { done($0, $1) } }
            guard confirmed == .done else { throw Failure.binding }
        }
        return info?.protocolVersion ?? 0
    }

    private func rows<T>(seconds: Int, _ send: (@escaping ([T]?, Error?) -> Void) -> Void) async throws -> [T] {
        try await request(seconds: seconds) { done in send { values, error in done(values ?? [], error) } }
    }

    private func monitorState(_ monitor: KBMonitor) async throws -> KBMonitor.Setting {
        let enabled: Bool
        switch monitor {
        case .heart:
            let minutes: Int = try await request(seconds: 5) { done in sdk.getHeartrateMonitoringInterval { done($0, $1) } }
            guard minutes >= 0 else { throw Failure.unavailable }
            return .init(enabled: minutes > 0, minutes: minutes)
        case .oxygen: enabled = try await request(seconds: 5) { done in sdk.getSpO2MonitorEnable { done($0, $1) } }
        case .stress: enabled = try await request(seconds: 5) { done in sdk.getStressMonitorEnable { done($0, $1) } }
        case .hrv: enabled = try await request(seconds: 5) { done in center.getAutoTrackHRV { done($0, $1) } }
        }
        return .init(enabled: enabled)
    }

    func setMonitor(_ monitor: KBMonitor, enabled: Bool) async throws -> KBMonitor.Setting {
        let accepted: Bool = try await request(seconds: 10) { done in
            let callback: (Bool, Error?) -> Void = { done($0, $1) }
            switch monitor {
            case .heart: sdk.setHeartrateMonitoringInterval(enabled ? 5 : 0, callback: callback)
            case .oxygen: sdk.setSpO2MonitorEnable(enabled, callback: callback)
            case .stress: sdk.setStressMonitorEnable(enabled, callback: callback)
            case .hrv: center.setAutoHRVWithStatus(enabled ? 1 : 0, callback: callback)
            }
        }
        guard accepted else { throw Failure.unavailable }
        return try await monitorState(monitor)
    }

    func read(version: Int, model: String, vitalsOnly: Bool = false, progress: (String) -> Void) async throws -> KB09History {
        var data = KB09History()
        let timeout = vitalsOnly ? 8 : 30
        func optional<T>(_ label: String, _ send: (@escaping ([T]?, Error?) -> Void) -> Void) async throws -> [T] {
            try Task.checkCancellation()
            progress(label)
            do {
                let values = try await rows(seconds: timeout, send)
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
        let isKB06 = model == "KB06"
        for bigData in [version >= 100, version < 100] {
            if bigData {
                if !vitalsOnly, nights.isEmpty {
                    let points: [HwSleepPoint] = try await optional("睡眠分期") { center.getSleepBigData(callback: $0) }
                    data.receivedSleepPoints = !points.isEmpty
                    if !points.isEmpty { nights = HwSleep.fromSleepPoints(points) }
                }
                if heart.isEmpty { heart = try await optional("心率历史") { center.getHeartRateBigData(callback: $0) } }
                if !vitalsOnly, steps.isEmpty { steps = try await optional("活动记录") { center.getSportDetailBigData(callback: $0) } }
                continue
            }
            guard nights.isEmpty || heart.isEmpty || steps.isEmpty || model == "KB06" else { continue }
            let counts: Counts? = try? await request(seconds: timeout) { done in
                sdk.getHealthDataCount { a, s, h, f, error in done((a, s, h, f), error) }
            }
            guard let counts else { continue }
            #if DEBUG
            print("KB: legacy counts \(counts)")
            #endif
            if !vitalsOnly, nights.isEmpty, counts.sleep > 0 { nights = try await optional("睡眠") { sdk.getSleeps(counts.sleep, callback: $0) } }
            if (heart.isEmpty || isKB06), counts.heart > 0 {
                let legacy: [HwHeartRate] = try await optional("心率") { sdk.getHeartrates(counts.heart, callback: $0) }
                if isKB06 {
                    for row in legacy {
                        if row.resting { data.restingHeart.append((row.time, Double(row.bmp))) }
                        else { data.supplemental.append((row.time, .heart, Double(row.bmp))) }
                    }
                } else { heart = legacy }
            }
            if !vitalsOnly, steps.isEmpty, counts.steps > 0 { steps = try await optional("步数") { sdk.getActivities(counts.steps, callback: $0) } }
            if counts.combined > 0 {
                let combined: [HwHeartrateFatigue] = try await optional("血氧与压力") {
                    sdk.getHeartrateFatigues(counts.combined, callback: $0)
                }
                for row in combined {
                    data.addLegacy(milliseconds: row.time, stress: row.stress, oxygen: row.bloodOxygen)
                }
            }
        }
        if isKB06 || heart.isEmpty {
            let newest: HwHeartRate? = try? await request(seconds: 6) { done in sdk.getNewestHeartrate { done($0, $1) } }
            if let newest, newest.time > 0, newest.bmp > 0 {
                if isKB06 && newest.resting { data.restingHeart.append((newest.time, Double(newest.bmp))) }
                else { data.supplemental.append((newest.time, .heart, Double(newest.bmp))) }
            }
        }
        data.nights = nights.map { night in
            .init(start: night.startTime, end: night.endTime,
                  points: night.sleepPoints.map { ($0.time, $0.status.rawValue) })
        }
        data.activities = steps.map { ($0.time, $0.step) }
        for row in heart {
            if isKB06 && row.resting { data.restingHeart.append((row.time, Double(row.bmp))) }
            else { data.readings.append((row.time, .heart, Double(row.bmp))) }
        }
        if isKB06, version >= 100, center.responds(to: NSSelectorFromString("getRestingHeartRateBigDataWithCallback:")) {
            let resting: [HwHeartRate] = try await optional("静息心率") { center.getRestingHeartRateBigData(callback: $0) }
            data.restingHeart += resting.map { ($0.time, Double($0.bmp)) }
        }
        if isKB06 || !data.supplemental.contains(where: { $0.kind == .oxygen }) {
            let oxygen: [HwSpo2] = try await optional("血氧") { center.getBloodOxygenBigData(callback: $0) }
            for row in oxygen { data.readings.append((row.time, .oxygen, Double(row.spo2))) }
        }
        if isKB06 || !data.supplemental.contains(where: { $0.kind == .stress }) {
            let stress: [HwStress] = try await optional("压力") { center.getStressBigData(callback: $0) }
            for row in stress { data.readings.append((row.time, .stress, Double(row.stress))) }
        }
        let hrv: [HwHrv] = try await optional("HRV") { center.getHrvBigData(callback: $0) }
        for row in hrv { data.readings.append((row.time, .hrv, Double(row.hrv))) }
        if vitalsOnly {
            try Task.checkCancellation()
            return data
        }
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
                if model != "KB06", data.monitors[monitor]?.enabled == false { data.disabled.append(monitor.rawValue) }
            }
            #if DEBUG
            print("KB: clockRead=\(date != nil), mismatch=\(data.clockMismatch), monitors=\(data.monitors)")
            #endif
        }
        try Task.checkCancellation()
        return data
    }
}
#endif
