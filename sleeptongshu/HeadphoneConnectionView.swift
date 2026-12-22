import SwiftUI
import AVKit
import AVFoundation

struct HeadphoneConnectionEntry: View {
    var body: some View {
        NavigationLink { HeadphoneConnectionView() } label: {
            HStack(spacing: 16) {
                Image(systemName: "headphones").font(.system(size: 32, weight: .medium))
                    .foregroundStyle(SleepPalette.rem).frame(width: 68, height: 68)
                    .background(SleepPalette.rem.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 6) {
                    Text("连接蓝牙耳机").font(.headline)
                    Text("L6 · 睡前声音陪伴").font(.caption).foregroundStyle(SleepPalette.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption)
            }.foregroundStyle(SleepPalette.ink).padding(18)
                .background { CanopyCardSurface(tint: SleepPalette.rem) }
        }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("headphoneConnectionEntry")
    }
}

/// iOS owns Bluetooth audio pairing; a BLE GATT connection is not an audio route.
struct HeadphoneConnectionView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var outputName = "iPhone"
    @State private var bluetoothOutput = false
    @State private var showsPairing = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Button { showsPairing = true } label: {
                    VStack(spacing: 20) {
                        ZStack {
                            Circle().fill(SleepPalette.rem.opacity(0.12)).frame(width: 200, height: 200)
                            Circle().stroke(SleepPalette.rem.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 8])).frame(width: 224, height: 224)
                            Image(systemName: "headphones").font(.system(size: 100, weight: .light)).foregroundStyle(SleepPalette.rem)
                        }.frame(maxWidth: .infinity).padding(.top, 16)
                        Text("L6 蓝牙耳机").font(.title2.weight(.semibold))
                        Label("查看配对步骤", systemImage: "hand.tap").font(.subheadline)
                    }.foregroundStyle(SleepPalette.ink).padding(.bottom, 12)
                }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("headphonePairingArt")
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
                    Text("已配对的 L6 可在系统输出列表中选择。").font(.caption).foregroundStyle(SleepPalette.muted)
                }.padding(20).background { CanopyCardSurface(tint: SleepPalette.rem) }
                Label("首次配对：iPhone 设置 → 蓝牙 → L6", systemImage: "link")
                    .font(.subheadline).foregroundStyle(SleepPalette.ink).fixedSize(horizontal: false, vertical: true)
                NavigationLink { WhiteNoiseView() } label: {
                    Label("听一段睡前音乐", systemImage: "music.note").frame(maxWidth: .infinity)
                }.buttonStyle(GroveButtonStyle(.primary)).accessibilityIdentifier("headphoneOpenMusic")
            }.padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }.background { CanopyBackdrop() }.navigationTitle("连接蓝牙耳机").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .onAppear(perform: refreshOutput)
            .onChange(of: scenePhase) { _, phase in if phase == .active { refreshOutput() } }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { _ in refreshOutput() }
            .sheet(isPresented: $showsPairing) { HeadphonePairingGuide() }
    }
    private func refreshOutput() {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        outputName = outputs.map(\.portName).joined(separator: "、")
        if outputName.isEmpty { outputName = "尚未选择输出设备" }
        bluetoothOutput = outputs.contains { [.bluetoothA2DP, .bluetoothHFP, .bluetoothLE].contains($0.portType) }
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
