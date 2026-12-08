import SwiftUI

/// Manufacturer explanations stay attributed separately from the device's measured values.
struct BIAResultBlock: View {
    let title: String
    let text: String
    let tint: Color
    let identifier: String
    let showInfo: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var typeSize = 14.0

    var body: some View {
        Button(action: showInfo) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Circle().fill(tint).frame(width: 8, height: 8).accessibilityHidden(true)
                    Text(title).font(.system(size: typeSize, weight: .semibold))
                    Spacer(minLength: 4)
                    Image(systemName: "info.circle").accessibilityHidden(true)
                }
                Text(text).font(.system(size: typeSize)).foregroundStyle(SleepPalette.muted).lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier(identifier)
                Text("厂家说明 · 科普参考，非诊断").font(.caption2).foregroundStyle(SleepPalette.muted)
            }.padding(16).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background { CanopyCardSurface(tint: tint) }
        }.buttonStyle(GrovePressStyle())
            .accessibilityIdentifier(identifier + "-help")
            .accessibilityLabel(title + "：" + text + "，查看完整说明")
    }
}

/// Only this dock and the acquisition status observe BLE bursts; report charts stay still.
struct BIAMeasurementDock: View {
    @ObservedObject var client: WearableProbeClient
    @EnvironmentObject private var store: BIAStore
    @State private var showsConfirmation = false

    var body: some View {
        VStack(spacing: 8) {
            if !client.canMeasureBIA && !client.biaState.isActive {
                Text(client.isBusy ? "请等待设备同步结束" : "连接 BIO 后可测量")
                    .font(.caption).foregroundStyle(SleepPalette.muted)
            }
            Button {
                if client.biaState.isActive { client.cancelBIA() } else { showsConfirmation = true }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: client.biaState.isActive ? "stop.fill" : "waveform.path.ecg")
                    Text(client.biaState.isActive ? "停止" : "测量").font(.headline)
                    if client.biaState == .measuring {
                        Text("\(client.biaSecondsRemaining)s").font(.subheadline.monospacedDigit())
                    } else if client.biaState == .reading { ProgressView().tint(SleepPalette.onAccent) }
                }.frame(maxWidth: .infinity, minHeight: 58).padding(.horizontal, 20)
                    .foregroundStyle(SleepPalette.onAccent)
                    .background(SleepPalette.teal.gradient, in: Capsule())
                    .overlay { Capsule().strokeBorder(SleepPalette.onAccent.opacity(0.18), lineWidth: 1) }
            }.buttonStyle(GrovePressStyle())
                .disabled(!client.biaState.isActive && store.scope == nil)
                .accessibilityIdentifier("startBIA")
                .accessibilityLabel(client.biaState.isActive ? "停止体成分测量" : "测量")
        }.padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 12)
            .frame(maxWidth: 680).frame(maxWidth: .infinity)
            .background(SleepPalette.background.opacity(0.97))
            .overlay(alignment: .top) { Rectangle().fill(SleepPalette.line).frame(height: 0.5) }
            .accessibilityElement(children: .contain).accessibilityIdentifier("biaMeasurementDock")
            .sheet(isPresented: $showsConfirmation) {
                NavigationStack {
                    ScrollView { BIAMeasurementGuide().padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity) }
                        .background { CanopyBackdrop() }
                        .navigationTitle("测量前准备").navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { showsConfirmation = false } } }
                        .safeAreaInset(edge: .bottom) {
                            VStack(spacing: 8) {
                                if !client.canMeasureBIA {
                                    Text(client.isBusy ? "请等待设备同步结束" : "请先连接 BIO 手环")
                                        .font(.caption).foregroundStyle(SleepPalette.muted)
                                }
                                Button {
                                    guard client.canMeasureBIA, store.scope != nil else { return }
                                    showsConfirmation = false
                                    client.startBIA()
                                } label: {
                                    Label("开始测量", systemImage: "waveform.path.ecg").frame(maxWidth: .infinity, minHeight: 32)
                                }.buttonStyle(GroveButtonStyle(.primary))
                                    .disabled(!client.canMeasureBIA || store.scope == nil).accessibilityIdentifier("confirmStartBIA")
                            }.padding(20).background(SleepPalette.background)
                        }
                }.presentationDragIndicator(.visible)
            }
            .onChange(of: store.scope) { _, _ in showsConfirmation = false }
    }
}

struct BIAMeasurementGuide: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("轻触，了解身体的信号").font(.title2.bold())
            Image("BIAContact").resizable().scaledToFit()
                .frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .accessibilityLabel("手环佩戴在左手腕，右手手指轻触手环左右两侧电极，双手不要接触")
                .accessibilityIdentifier("biaMeasurementGuide")
            HStack(alignment: .top, spacing: 12) {
                step("佩戴手环", "applewatch", SleepPalette.teal)
                step("轻触两侧电极", "hand.point.up.left.fill", SleepPalette.rem)
                step("静待约35秒", "timer", SleepPalette.awake)
            }
            Text("双手不要相碰，保持安静。以设备说明为准。")
                .font(.caption).foregroundStyle(SleepPalette.muted)
        }.foregroundStyle(SleepPalette.ink)
    }
    private func step(_ title: String, _ symbol: String, _ tint: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.body).foregroundStyle(tint).frame(height: 22)
            Text(title).font(.caption2.weight(.medium)).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity)
    }
}
