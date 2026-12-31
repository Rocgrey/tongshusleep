import SwiftUI
import AVKit
import AVFoundation
import CoreBluetooth
import Combine

struct NearbyHeadphone: Identifiable, Equatable {
    let id: UUID
    let name: String
    let rssi: Int?
    let canConnect: Bool

    static func update(_ devices: inout [Self], id: UUID, advertised: String?, peripheral: String?,
                       rssi: Int, connectable: Bool?) {
        let index = devices.firstIndex { $0.id == id }
        let previous = index.map { devices[$0] }
        let name = DevicePresentation.bluetoothName(advertised: advertised, peripheral: peripheral,
                                                    previous: previous?.name, id: id)
        let item = Self(id: id, name: name, rssi: rssi == 127 ? nil : rssi,
                        canConnect: connectable ?? previous?.canConnect ?? true)
        if let index {
            // Keep rows stable while the user is tapping, even with repeated advertisements.
            if item != previous { devices[index] = item }
        } else if HeadphoneBLEScanner.recognizes(name) {
            devices.insert(item, at: 0)
        } else {
            devices.append(item)
        }
    }
}

@MainActor
final class HeadphoneBLEScanner: NSObject, ObservableObject {
    @Published private(set) var devices: [NearbyHeadphone] = []
    @Published private(set) var isScanning = false
    @Published private(set) var connectingID: UUID?
    @Published private(set) var connectedName: String?
    @Published private(set) var status = ""
    @Published private(set) var rememberedBLE: RememberedDevice?
    @Published private(set) var rememberedAudio: String
    @Published private(set) var forgotL6: Bool
    var hasBinding: Bool { rememberedBLE != nil || !rememberedAudio.isEmpty }
    private let defaults: UserDefaults
    private let historyKey = "lastL6BLEConnection"
    private let audioKey = "lastL6AudioName"
    private let forgetKey = "headphones.forgetL6"
    private var central: CBCentralManager?
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var pendingReconnect = false
    private var selected: NearbyHeadphone?
    private var timeout: Task<Void, Never>?
    private var wantsScan = false

    init(defaults: UserDefaults = .standard) {
        #if DEBUG
        let defaults = ProcessInfo.processInfo.arguments.contains("-ui-testing-l6-scan")
            ? UserDefaults(suiteName: "headphones-test-" + UUID().uuidString)! : defaults
        #endif
        self.defaults = defaults
        rememberedAudio = defaults.string(forKey: audioKey) ?? ""
        forgotL6 = defaults.bool(forKey: forgetKey)
        super.init()
        if let data = defaults.data(forKey: historyKey) {
            rememberedBLE = try? JSONDecoder().decode(RememberedDevice.self, from: data)
        }
    }

    func rememberAudio(_ name: String, explicit: Bool = false) {
        guard Self.recognizes(name), explicit || !forgotL6 else { return }
        if explicit { allowL6() }
        guard rememberedAudio != name else { return }
        rememberedAudio = name
        defaults.set(name, forKey: audioKey)
    }

    private func allowL6() {
        forgotL6 = false
        defaults.removeObject(forKey: forgetKey)
    }

    func forgetL6() {
        if pendingReconnect || selected.map({ Self.recognizes($0.name) }) == true {
            disconnect(message: "已解除 L6 绑定")
        }
        rememberedBLE = nil
        rememberedAudio = ""
        forgotL6 = true
        defaults.removeObject(forKey: historyKey)
        defaults.removeObject(forKey: audioKey)
        defaults.set(true, forKey: forgetKey)
    }

    nonisolated static func recognizes(_ name: String) -> Bool {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return value.range(of: #"(?<![A-Z0-9])L6(?![A-Z0-9])"#, options: .regularExpression) != nil
    }

    func startScan() {
        guard selected == nil, !isScanning, !pendingReconnect else { return }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing-l6-scan") {
            devices = [NearbyHeadphone(id: UUID(), name: "L6", rssi: -45, canConnect: true),
                       NearbyHeadphone(id: UUID(), name: "卧室音箱", rssi: -54, canConnect: true)]
            return
        }
        #endif
        wantsScan = true
        if central == nil { central = CBCentralManager(delegate: self, queue: nil) }
        guard let central else { return }
        guard central.state == .poweredOn else {
            updateUnavailable(central.state)
            return
        }
        devices.removeAll()
        peripherals.removeAll()
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        isScanning = true
        status = "正在搜索附近蓝牙设备…"
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(12)) } catch { return }
            self?.stopScan()
        }
    }

    func stopScan() {
        wantsScan = false
        guard isScanning else { return }
        timeout?.cancel()
        central?.stopScan()
        status = devices.isEmpty ? "未发现附近的 BLE 广播" : "发现 \(devices.count) 台 BLE 设备"
        isScanning = false
    }

    func reconnect() {
        guard let rememberedBLE, selected == nil else { return }
        stopScan()
        pendingReconnect = true
        connectingID = rememberedBLE.id
        if central == nil { central = CBCentralManager(delegate: self, queue: nil) }
        guard let central else { return }
        if central.state == .unknown || central.state == .resetting {
            status = "正在准备蓝牙连接…"
            return
        }
        pendingReconnect = false
        connectingID = nil
        guard central.state == .poweredOn else { updateUnavailable(central.state); return }
        let id = rememberedBLE.id
        guard let peripheral = central.retrievePeripherals(withIdentifiers: [id]).first else {
            status = "未找到上次的 BLE 设备，请确认耳机已开机并靠近手机"
            return
        }
        peripherals[id] = peripheral
        connect(NearbyHeadphone(id: id, name: rememberedBLE.name, rssi: nil, canConnect: true))
    }

    func connect(_ device: NearbyHeadphone) {
        guard device.canConnect, selected == nil else { return }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing-l6-scan") {
            selected = device
            didConnect(device)
            return
        }
        #endif
        guard let peripheral = peripherals[device.id], let central, central.state == .poweredOn else {
            status = "设备已不可用，请重新扫描"
            return
        }
        stopScan()
        selected = device
        connectingID = device.id
        status = "正在连接 \(device.name)…"
        central.connect(peripheral, options: nil)
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(12)) } catch { return }
            self?.disconnect(message: "连接超时，请重试")
        }
    }

    func disconnect(message: String = "已断开蓝牙数据通道") {
        timeout?.cancel()
        pendingReconnect = false
        if let selected, let peripheral = peripherals[selected.id] { central?.cancelPeripheralConnection(peripheral) }
        selected = nil
        connectingID = nil
        connectedName = nil
        status = message
    }

    private func updateUnavailable(_ state: CBManagerState) {
        switch state {
        case .poweredOff: status = "请先打开 iPhone 蓝牙"
        case .unauthorized: status = "请在 iPhone 设置中允许本 App 使用蓝牙"
        case .unsupported: status = "此设备不支持蓝牙扫描"
        default: status = "正在准备蓝牙扫描…"
        }
    }
}

extension HeadphoneBLEScanner: @preconcurrency CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            if pendingReconnect { reconnect() }
            else if wantsScan { startScan() }
        } else {
            if isScanning { stopScan() }
            if selected != nil || (pendingReconnect && central.state != .resetting && central.state != .unknown) { disconnect() }
            devices.removeAll()
            peripherals.removeAll()
            updateUnavailable(central.state)
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard isScanning else { return }
        peripherals[peripheral.identifier] = peripheral
        var updated = devices
        NearbyHeadphone.update(&updated, id: peripheral.identifier,
                               advertised: advertisementData[CBAdvertisementDataLocalNameKey] as? String,
                               peripheral: peripheral.name, rssi: RSSI.intValue,
                               connectable: advertisementData[CBAdvertisementDataIsConnectable] as? Bool)
        if updated != devices { devices = updated }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard let selected, selected.id == peripheral.identifier else { central.cancelPeripheralConnection(peripheral); return }
        didConnect(selected)
    }

    private func didConnect(_ selected: NearbyHeadphone) {
        timeout?.cancel()
        connectingID = nil
        connectedName = selected.name
        if Self.recognizes(selected.name) {
            allowL6()
            let device = RememberedDevice(id: selected.id, name: selected.name, lastConnected: Date())
            rememberedBLE = device
            defaults.set(try? JSONEncoder().encode(device), forKey: historyKey)
        }
        status = "已连接 BLE 数据通道，尚未确认音频输出"
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        if selected?.id == peripheral.identifier { disconnect(message: "连接失败，请重试") }
    }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if selected?.id == peripheral.identifier { disconnect(message: "蓝牙数据连接已断开") }
    }
}

struct HeadphoneConnectionEntry: View {
    var showsNearbyDevices = true

    var body: some View {
        NavigationLink { HeadphoneConnectionView(showsNearbyDevices: showsNearbyDevices) } label: {
            DeviceEntryLabel(title: "连接蓝牙耳机", subtitle: "选择耳机与声音输出", symbol: "headphones", tint: SleepPalette.rem)
        }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("headphoneConnectionEntry")
    }
}

struct DeviceEntryLabel: View {
    let title: String
    let subtitle: String
    let symbol: String
    let tint: Color
    var body: some View {
            HStack(spacing: 16) {
                Image(systemName: symbol).font(.system(size: 30, weight: .medium))
                    .foregroundStyle(tint).frame(width: 60, height: 60)
                    .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.headline)
                    Text(subtitle).font(.caption).foregroundStyle(SleepPalette.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption)
            }.foregroundStyle(SleepPalette.ink).padding(18)
                .background { CanopyCardSurface(tint: tint) }
    }
}

/// iOS owns Bluetooth audio pairing; a BLE GATT connection is not an audio route.
struct HeadphoneConnectionView: View {
    let showsNearbyDevices: Bool

    private enum Panel: Identifiable {
        case pairing, audio, connect(NearbyHeadphone)
        var id: String {
            switch self {
            case .pairing: "pairing"
            case .audio: "audio"
            case .connect(let device): device.id.uuidString
            }
        }
    }

    @Environment(\.scenePhase) private var scenePhase
    @State private var outputName = "iPhone"
    @State private var bluetoothOutput = false
    @State private var systemL6: String?
    @State private var l6Output: String?
    @State private var panel: Panel?
    @State private var offeredL6 = false
    @State private var confirmingForget = false
    @StateObject private var scanner = HeadphoneBLEScanner()
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 16) {
                    Label(bluetoothOutput ? "蓝牙音频输出" : "当前声音输出", systemImage: bluetoothOutput ? "headphones" : "speaker.wave.2")
                        .font(.headline)
                    HStack(spacing: 16) {
                        Text(outputName).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("headphoneCurrentOutput")
                        Spacer(minLength: 0)
                        SystemAudioRoutePicker().frame(width: 60, height: 60)
                            .accessibilityIdentifier("headphoneRoutePicker")
                    }
                    if !showsNearbyDevices { l6Controls }
                }.padding(20).background { CanopyCardSurface(tint: SleepPalette.rem) }
                if showsNearbyDevices { scanPanel }
                Button { panel = .pairing } label: {
                    DeviceEntryLabel(title: "L6 蓝牙耳机", subtitle: "首次音频配对", symbol: "headphones", tint: SleepPalette.rem)
                }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("headphonePairingArt")
                NavigationLink { WhiteNoiseView() } label: {
                    Label("音乐与白噪音", systemImage: "music.note").frame(maxWidth: .infinity)
                }.buttonStyle(GroveButtonStyle(.primary)).accessibilityIdentifier("headphoneOpenMusic")
            }.padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }.background { CanopyBackdrop() }.navigationTitle("连接蓝牙耳机").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .onAppear { refreshAndScanIfNeeded() }
            .onChange(of: scanner.devices) { _, devices in
                guard canOfferL6, let match = devices.first(where: {
                    $0.canConnect && HeadphoneBLEScanner.recognizes($0.name)
                }) else { return }
                offerConnection(match)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { refreshAndScanIfNeeded() } else { scanner.stopScan() }
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { _ in refreshOutput() }
            .onDisappear {
                scanner.stopScan()
                if busy { scanner.disconnect() }
            }
            .sheet(item: $panel) { item in
                switch item {
                case .pairing: HeadphonePairingGuide()
                case .audio: connectionPrompt(nil)
                case .connect(let device): connectionPrompt(device)
                }
            }
            .alert("解除 L6 绑定？", isPresented: $confirmingForget) {
                Button("取消", role: .cancel) {}
                Button("解除绑定", role: .destructive) {
                    offeredL6 = true
                    scanner.forgetL6()
                    if showsNearbyDevices { scanner.startScan() }
                }
            } message: {
                Text("将清除 App 内的 L6 记录。iPhone 的蓝牙配对和声音输出不会改变。")
            }
    }

    private var busy: Bool { scanner.connectingID != nil || scanner.connectedName != nil }
    private var canOfferL6: Bool {
        !offeredL6 && !scanner.forgotL6 && !busy && panel == nil && !confirmingForget && l6Output == nil
    }

    private func offerConnection(_ device: NearbyHeadphone) {
        offeredL6 = true
        panel = .connect(device)
    }

    private func connectionPrompt(_ device: NearbyHeadphone?) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "headphones.circle.fill").font(.system(size: 54)).foregroundStyle(SleepPalette.teal)
            Text("L6 已找到").font(.title2.bold())
            if let device {
                Text("是否连接 \(device.name)？音频输出仍由 iPhone 管理。")
                    .font(.subheadline).foregroundStyle(SleepPalette.muted)
                Button("连接 L6") {
                    panel = nil
                    guard let current = scanner.devices.first(where: { $0.id == device.id && $0.canConnect }),
                          HeadphoneBLEScanner.recognizes(current.name) else {
                        scanner.startScan()
                        return
                    }
                    scanner.connect(current)
                }.buttonStyle(GroveButtonStyle(.primary))
            } else {
                Text("要使用 L6 吗？请在系统声音输出中选择耳机。")
                    .font(.subheadline).foregroundStyle(SleepPalette.muted)
                SystemAudioRoutePicker().frame(width: 60, height: 60)
                    .accessibilityIdentifier("l6PromptRoutePicker")
            }
            Button("暂不连接", role: .cancel) { panel = nil }.frame(minHeight: 44)
        }.multilineTextAlignment(.center).padding(20).frame(maxWidth: .infinity)
            .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }

    private func refreshAndScanIfNeeded() {
        refreshOutput()
        if showsNearbyDevices, !scanner.hasBinding, systemL6 == nil || scanner.forgotL6 {
            scanner.startScan()
        }
    }

    private var scanPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("附近蓝牙设备", systemImage: "dot.radiowaves.left.and.right").font(.headline)
                Spacer()
                Button(scanner.isScanning ? "停止" : "扫描设备") {
                    if scanner.isScanning { scanner.stopScan() }
                    else { offeredL6 = false; scanner.startScan() }
                }.font(.subheadline.weight(.medium)).frame(minHeight: 44)
                    .disabled(busy).accessibilityIdentifier("headphoneRescan")
            }
            l6Controls
            Text("BLE 仅用于数据连接，耳机声音由 iPhone 选择输出。")
                .font(.caption).foregroundStyle(SleepPalette.muted)
            LazyVStack(spacing: 0) {
                ForEach(scanner.devices) { device in
                    Divider()
                    deviceRow(device)
                }
            }
        }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background { CanopyCardSurface(tint: SleepPalette.teal) }
    }

    private var l6Controls: some View {
        Group {
            if let systemL6 {
                Label(systemL6, systemImage: "headphones")
                    .font(.subheadline.weight(.medium)).foregroundStyle(SleepPalette.teal)
                    .accessibilityIdentifier("systemConnectedL6")
            } else if !scanner.rememberedAudio.isEmpty {
                Label("\(scanner.rememberedAudio) · 曾连接，当前未检测到音频", systemImage: "clock.arrow.circlepath")
                    .font(.subheadline.weight(.medium))
                    .accessibilityIdentifier("rememberedL6Audio")
            }
            if let saved = scanner.rememberedBLE,
               !scanner.devices.contains(where: { $0.id == saved.id }), !busy {
                Button { scanner.reconnect() } label: {
                    HStack {
                        Label(saved.name, systemImage: "headphones")
                        Spacer()
                        Text("重连 BLE").font(.subheadline)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("reconnectL6BLE")
            }
            if !scanner.status.isEmpty {
                HStack {
                    if scanner.isScanning || scanner.connectingID != nil { ProgressView().controlSize(.small) }
                    Text(scanner.status).font(.caption).foregroundStyle(SleepPalette.muted)
                        .accessibilityIdentifier("headphoneScanStatus")
                }
            }
            if let connected = scanner.connectedName {
                Label("\(connected) · BLE 已连接", systemImage: "checkmark.circle.fill").foregroundStyle(SleepPalette.teal)
            }
            if busy {
                Button(scanner.connectedName == nil ? "取消连接" : "断开数据连接") { scanner.disconnect() }.frame(minHeight: 44)
            }
            if scanner.hasBinding {
                Button(role: .destructive) { confirmingForget = true } label: {
                    Label("解除绑定", systemImage: "minus.circle").frame(minHeight: 44)
                }.accessibilityIdentifier("forgetL6")
            } else if let l6Output, scanner.forgotL6 {
                Button("重新记住 L6") { scanner.rememberAudio(l6Output, explicit: true) }.frame(minHeight: 44)
            }
        }
    }

    private func deviceRow(_ device: NearbyHeadphone) -> some View {
        Button {
            if HeadphoneBLEScanner.recognizes(device.name) { offerConnection(device) }
            else { scanner.connect(device) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: HeadphoneBLEScanner.recognizes(device.name) ? "headphones" : "dot.radiowaves.left.and.right")
                    .foregroundStyle(SleepPalette.rem).frame(width: 32)
                VStack(alignment: .leading, spacing: 4) {
                    Text(device.name).font(.subheadline.weight(.semibold))
                    let signal = device.rssi.map { "\($0) dBm · " } ?? ""
                    Text(signal + (device.canConnect ? "BLE" : "仅广播"))
                        .font(.caption).foregroundStyle(SleepPalette.muted)
                }
                Spacer()
                if scanner.connectingID == device.id { ProgressView() }
                else if device.canConnect { Image(systemName: "chevron.right").font(.caption) }
            }.padding(.vertical, 10).contentShape(Rectangle())
        }.buttonStyle(GrovePressStyle()).disabled(!device.canConnect || busy)
    }
    private func refreshOutput() {
        defer {
            if let l6Output {
                scanner.rememberAudio(l6Output)
                if case .audio = panel { panel = nil }
            } else if systemL6 != nil, canOfferL6, !scanner.hasBinding {
                offeredL6 = true
                panel = .audio
            }
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing-l6-input") {
            outputName = "iPhone"
            bluetoothOutput = false
            systemL6 = "L6 · 系统音频输入可用，未选为输出"
            return
        }
        #endif
        let session = AVAudioSession.sharedInstance()
        let outputs = session.currentRoute.outputs
        let bluetoothTypes: Set<AVAudioSession.Port> = [.bluetoothA2DP, .bluetoothHFP, .bluetoothLE]
        outputName = outputs.map(\.portName).joined(separator: "、")
        if outputName.isEmpty { outputName = "尚未选择输出设备" }
        bluetoothOutput = outputs.contains { bluetoothTypes.contains($0.portType) }
        func isL6(_ port: AVAudioSessionPortDescription) -> Bool {
            bluetoothTypes.contains(port.portType) && HeadphoneBLEScanner.recognizes(port.portName)
        }
        if let output = outputs.first(where: isL6) {
            l6Output = output.portName
            systemL6 = "\(output.portName) · 正在输出音频"
        } else if let input = (session.currentRoute.inputs + (session.availableInputs ?? [])).first(where: isL6) {
            l6Output = nil
            systemL6 = "\(input.portName) · 系统音频输入可用，未选为输出"
        } else {
            l6Output = nil
            systemL6 = nil
        }
    }
}

private struct SystemAudioRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.prioritizesVideoDevices = false
        view.accessibilityLabel = "选择耳机或其他声音输出设备"
        return view
    }
    func updateUIView(_ view: AVRoutePickerView, context: Context) {
        view.tintColor = UIColor(SleepPalette.ink)
        view.activeTintColor = UIColor(SleepPalette.rem)
    }
}

private struct HeadphonePairingGuide: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Image(systemName: "headphones").font(.system(size: 84, weight: .light))
                        .foregroundStyle(SleepPalette.rem).frame(maxWidth: .infinity).padding(20)
                    step("1", symbol: "power", text: "按耳机说明，让 L6 进入配对状态")
                    step("2", symbol: "gearshape", text: "打开 iPhone「设置 → 蓝牙」")
                    step("3", symbol: "hand.tap", text: "在其他设备中点选 L6 完成配对")
                    step("4", symbol: "airplay.audio", text: "返回 APP，查看 L6 是否为当前声音输出")
                    Text("iOS 由系统管理耳机扫描与音频配对，App 不能直接扫描并配对普通蓝牙音频耳机。完成一次配对后，后续连接由耳机与系统管理。")
                        .font(.footnote).foregroundStyle(SleepPalette.muted)
                }.padding(24)
            }.background { CanopyBackdrop() }.navigationTitle("L6 配对步骤").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
    private func step(_ number: String, symbol: String, text: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.title2).foregroundStyle(SleepPalette.rem).frame(width: 40)
            Text(number + " · " + text).font(.body).foregroundStyle(SleepPalette.ink)
        }
    }
}
