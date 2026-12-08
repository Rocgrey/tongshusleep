import SwiftUI

/// Separate surfaces echo the vendor report without copying its health judgments.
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

    var body: some View {
        VStack(spacing: 8) {
            if !client.canMeasureBIA && !client.biaState.isActive {
                Text(client.isBusy ? "请等待设备同步结束" : "连接 BIO 后可测量")
                    .font(.caption).foregroundStyle(SleepPalette.muted)
            }
            Button {
                if client.biaState.isActive { client.cancelBIA() } else { client.startBIA() }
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
                .disabled(!client.biaState.isActive && (!client.canMeasureBIA || store.scope == nil))
                .accessibilityIdentifier("startBIA")
                .accessibilityLabel(client.biaState.isActive ? "停止体成分测量" : "测量")
        }.padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 12)
            .frame(maxWidth: 680).frame(maxWidth: .infinity)
            .background(SleepPalette.background.opacity(0.97))
            .overlay(alignment: .top) { Rectangle().fill(SleepPalette.line).frame(height: 0.5) }
            .accessibilityElement(children: .contain).accessibilityIdentifier("biaMeasurementDock")
    }
}
