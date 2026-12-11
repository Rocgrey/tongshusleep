import SwiftUI

enum BIARangeColor {
    static func color(_ label: String) -> Color {
        switch label {
        case "正常", "良好": CanopyTheme.color { $0.chart(2) }
        case "偏低", "偏瘦": CanopyTheme.color { $0.chart(6) }
        case "超高", "肥胖": CanopyTheme.color { $0.chart(0).mix(CanopyRGB(0), 0.2).readable(on: $0.legibleSurfaces, minimum: 3) }
        default: CanopyTheme.color { $0.chart(0) }
        }
    }
}

/// Educational notes stay attributed separately from the device's measured values.
struct BIAResultBlock: View {
    let title: String
    let text: String
    let tint: Color
    let identifier: String
    let showInfo: () -> Void
    var embedded = false
    @ScaledMetric(relativeTo: .subheadline) private var typeSize = 14.0
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: showInfo) {
                HStack(spacing: 8) {
                    Circle().fill(tint).frame(width: 8, height: 8).accessibilityHidden(true)
                    Text(title).font(.system(size: typeSize, weight: .semibold))
                    Spacer(minLength: 4)
                    Image(systemName: "info.circle").accessibilityHidden(true)
                }.frame(minHeight: 28).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier(identifier + "-help")
                .accessibilityLabel(title + "：" + text + "，查看完整说明")
                Text(text).font(.system(size: typeSize)).foregroundStyle(SleepPalette.muted).lineLimit(expanded ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier(identifier)
                if text.count > 38 || text.contains("\n") {
                    Button(expanded ? "收起" : "展开全文") { expanded.toggle() }
                        .font(.caption.weight(.semibold)).frame(minHeight: 44)
                        .accessibilityIdentifier(identifier + "-expand")
                }
                Text(BIAReferenceCatalog.attribution).font(.caption2).foregroundStyle(SleepPalette.muted)
            }.padding(16).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background { if !embedded { CanopyCardSurface(tint: tint) } }
    }
}

/// Only this dock and the acquisition status observe BLE bursts; report charts stay still.
struct BIAMeasurementDock: View {
    @ObservedObject var client: WearableProbeClient
    @EnvironmentObject private var store: BIAStore
    @State private var showsConfirmation = false

    var body: some View {
        VStack(spacing: 8) {
            if client.biaMeasurementPending {
                Label("等待同步完成后测量 · 可取消", systemImage: "clock").font(.caption).foregroundStyle(SleepPalette.teal)
            } else if !client.canMeasureBIA && !client.biaState.isActive {
                Text(client.isBusy ? "正在同步 · 可预约本次测量" : "连接 BIO 后可测量")
                    .font(.caption).foregroundStyle(SleepPalette.muted)
            }
            Button {
                if client.biaState.isActive || client.biaMeasurementPending { client.cancelBIA() } else { showsConfirmation = true }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: client.biaState.isActive || client.biaMeasurementPending ? "stop.fill" : "waveform.path.ecg")
                    Text(client.biaMeasurementPending ? "取消等待" : client.biaState.isActive ? "停止" : "测量").font(.headline)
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
                .accessibilityLabel(client.biaMeasurementPending ? "取消等待测量" : client.biaState.isActive ? "停止体成分测量" : "测量")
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
                                    Text(client.canQueueBIA ? "同步结束后自动开始，请保持电极接触；离开本页会取消。" : "请先连接 BIO 手环")
                                        .font(.caption).foregroundStyle(SleepPalette.muted)
                                }
                                Button {
                                    guard client.canMeasureBIA || client.canQueueBIA, store.scope != nil else { return }
                                    showsConfirmation = false
                                    client.requestBIAAfterSync()
                                } label: {
                                    Label(client.canQueueBIA ? "同步后测量" : "开始测量", systemImage: "waveform.path.ecg").frame(maxWidth: .infinity, minHeight: 32)
                                }.buttonStyle(GroveButtonStyle(.primary))
                                    .disabled((!client.canMeasureBIA && !client.canQueueBIA) || store.scope == nil).accessibilityIdentifier("confirmStartBIA")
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
