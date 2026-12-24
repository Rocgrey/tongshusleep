import SwiftUI
import AVKit
import AVFoundation
import CoreBluetooth
import Combine

struct NearbyHeadphone: Identifiable {
    let peripheral: CBPeripheral
    var name: String
    var rssi: Int
    var id: UUID { peripheral.identifier }
}

@MainActor
final class HeadphoneBLEScanner: NSObject, ObservableObject {
    @Published private(set) var devices: [NearbyHeadphone] = []
    @Published private(set) var isScanning = false
    @Published private(set) var connectingID: UUID?
    @Published private(set) var connectedName: String?
    @Published private(set) var status = "正在准备蓝牙扫描…"
    private var central: CBCentralManager?
    private var selected: NearbyHeadphone?
    private var timeout: Task<Void, Never>?
    private var wantsScan = false

    nonisolated static func recognizes(_ name: String) -> Bool {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return value == "L6" || value.hasPrefix("L6-") || value.hasPrefix("L6_") || value.hasPrefix("L6 ")
    }

    func startScan() {
        guard selected == nil, !isScanning else { return }
        wantsScan = true
        if central == nil { central = CBCentralManager(delegate: self, queue: nil) }
        guard let central else { return }
        guard central.state == .poweredOn else {
            updateUnavailable(central.state)
            return
        }
        devices.removeAll()
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        isScanning = true
        status = "正在扫描附近的 L6…"
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(12)) } catch { return }
            self?.stopScan()
        }
    }

    func stopScan() {
        wantsScan = false
        timeout?.cancel()
        central?.stopScan()
        if isScanning { status = devices.isEmpty ? "未发现广播 BLE 的 L6" : "请选择耳机" }
        isScanning = false
    }

    func connect(_ device: NearbyHeadphone) {
        guard selected == nil, let central, central.state == .poweredOn else { return }
        stopScan()
        selected = device
        connectingID = device.id
        status = "正在连接 \(device.name)…"
        central.connect(device.peripheral, options: nil)
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(12)) } catch { return }
            self?.disconnect(message: "连接超时，请重试")
        }
    }

    func disconnect(message: String = "已断开蓝牙数据通道") {
        timeout?.cancel()
        if let selected { central?.cancelPeripheralConnection(selected.peripheral) }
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
            if wantsScan { startScan() }
        } else {
            if isScanning { stopScan() }
            if selected != nil { disconnect() }
            updateUnavailable(central.state)
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? peripheral.name?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? "未命名设备 · \(peripheral.identifier.uuidString.prefix(4))"
        guard isScanning, Self.recognizes(name), advertisementData[CBAdvertisementDataIsConnectable] as? Bool != false else { return }
        let item = NearbyHeadphone(peripheral: peripheral, name: name, rssi: RSSI.intValue)
        if let index = devices.firstIndex(where: { $0.id == item.id }) { devices[index] = item }
        else { devices.append(item) }
        devices.sort { $0.rssi > $1.rssi }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard let selected, selected.id == peripheral.identifier else { central.cancelPeripheralConnection(peripheral); return }
        timeout?.cancel()
        connectingID = nil
        connectedName = selected.name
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
    var body: some View {
        NavigationLink { HeadphoneConnectionView() } label: {
            DeviceEntryLabel(title: "连接蓝牙耳机", subtitle: "L6 · 睡前声音陪伴", symbol: "headphones", tint: SleepPalette.rem)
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
    @Environment(\.scenePhase) private var scenePhase
    @State private var outputName = "iPhone"
    @State private var bluetoothOutput = false
    @State private var systemL6: String?
    @State private var showsPairing = false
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
                    if let systemL6 {
                        Label(systemL6, systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.medium)).foregroundStyle(SleepPalette.teal)
                            .accessibilityIdentifier("systemConnectedL6")
                    } else {
                        Text("已配对的 L6 可在系统输出列表中选择。").font(.caption).foregroundStyle(SleepPalette.muted)
                    }
                }.padding(20).background { CanopyCardSurface(tint: SleepPalette.rem) }
                scanPanel
                Button { showsPairing = true } label: {
                    DeviceEntryLabel(title: "L6 蓝牙耳机", subtitle: "首次音频配对", symbol: "headphones", tint: SleepPalette.rem)
                }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("headphonePairingArt")
                NavigationLink { WhiteNoiseView() } label: {
                    Label("音乐与白噪音", systemImage: "music.note").frame(maxWidth: .infinity)
                }.buttonStyle(GroveButtonStyle(.primary)).accessibilityIdentifier("headphoneOpenMusic")
            }.padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }.background { CanopyBackdrop() }.navigationTitle("连接蓝牙耳机").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .onAppear { refreshOutput(); scanner.startScan() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { refreshOutput(); scanner.startScan() } else { scanner.stopScan() }
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { _ in refreshOutput() }
            .onDisappear { scanner.stopScan(); scanner.disconnect() }
            .sheet(isPresented: $showsPairing) { HeadphonePairingGuide() }
    }

    private var scanPanel: some View {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label("附近 BLE 数据设备", systemImage: "dot.radiowaves.left.and.right").font(.headline)
                        Spacer()
                        Button(scanner.isScanning ? "停止" : "重新扫描") { scanner.isScanning ? scanner.stopScan() : scanner.startScan() }
                            .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                            .disabled(scanner.connectingID != nil || scanner.connectedName != nil).accessibilityIdentifier("headphoneRescan")
                    }
                    Text(systemL6 != nil && !scanner.isScanning && scanner.devices.isEmpty
                         ? "系统已识别 L6，不需要 BLE 扫描即可使用音频。" : scanner.status)
                        .font(.caption).foregroundStyle(SleepPalette.muted)
                    if scanner.devices.isEmpty, scanner.isScanning {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 60)
                    }
                    if !scanner.devices.isEmpty {
                        ForEach(scanner.devices) { device in
                            Button { scanner.connect(device) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: device.name.localizedCaseInsensitiveContains("L6") ? "headphones" : "dot.radiowaves.left.and.right")
                                        .foregroundStyle(SleepPalette.rem).frame(width: 32)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(device.name).font(.subheadline.weight(.semibold))
                                        Text("\(device.rssi) dBm · BLE").font(.caption).foregroundStyle(SleepPalette.muted)
                                    }
                                    Spacer()
                                    if scanner.connectingID == device.id { ProgressView() }
                                    else { Image(systemName: "chevron.right").font(.caption) }
                                }.padding(.vertical, 10).contentShape(Rectangle())
                            }.buttonStyle(GrovePressStyle()).disabled(scanner.connectingID != nil || scanner.connectedName != nil)
                            Divider()
                        }
                    }
                    if scanner.devices.isEmpty, systemL6 == nil {
                        Text("这里只显示正在广播的 BLE 外设。普通蓝牙耳机请在 iPhone 设置中配对。")
                            .font(.caption).foregroundStyle(SleepPalette.muted)
                    }
                    if let connected = scanner.connectedName {
                        Label("\(connected) · BLE 已连接", systemImage: "checkmark.circle.fill").foregroundStyle(SleepPalette.teal)
                    }
                    if scanner.connectedName != nil || scanner.connectingID != nil {
                        Button(scanner.connectedName == nil ? "取消连接" : "断开数据连接") { scanner.disconnect() }.frame(minHeight: 44)
                    }
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                    .background { CanopyCardSurface(tint: SleepPalette.teal) }
    }
    private func refreshOutput() {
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
            systemL6 = "\(output.portName) · 正在输出音频"
        } else if let input = (session.currentRoute.inputs + (session.availableInputs ?? [])).first(where: isL6) {
            systemL6 = "\(input.portName) · 系统音频输入可用，未选为输出"
        } else {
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
                    step("4", symbol: "airplay.audio", text: "返回 App，选择 L6 为声音输出")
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
