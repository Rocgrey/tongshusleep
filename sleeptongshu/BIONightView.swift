import SwiftUI
import Charts

struct BIONightView: View {
    let record: SleepRecord
    let night: BIONight
    var compact = false
    @Environment(\.dynamicTypeSize) private var dynamicType
    @EnvironmentObject private var algorithm: BIOAlgorithmStore
    @State private var kind = VitalKind.heart
    private var observation: Bool { !record.hasSleepDuration }
    var body: some View {
        let summary = record.nightPresentation
        let available = summary.available
        let selectedKind = available.contains(kind) ? kind : available.first ?? .heart
        let samples = summary.series[selectedKind]?.samples ?? []
        VStack(alignment: .leading, spacing: 24) {
            if observation && !compact { VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("夜间观测", systemImage: "moon.stars.fill").font(.headline).foregroundStyle(SleepPalette.teal)
                    Spacer()
                    Text("\(night.samples.count) 条体征").font(.caption).foregroundStyle(SleepPalette.muted)
                }
                Text(record.metadata?.externalSource ?? "蓝牙设备").font(.subheadline).foregroundStyle(SleepPalette.muted)
                Text("先看已有的真实记录").font(.title2.weight(.semibold)).foregroundStyle(SleepPalette.ink)
                Text("尚未取得有效的睡眠阶段。以下为夜间实际采样，不能据此判断睡着时长。")
                    .font(.subheadline).foregroundStyle(SleepPalette.muted).fixedSize(horizontal: false, vertical: true)
                Label("观测 \(record.displayClock(record.start))–\(record.displayClock(record.end))", systemImage: "clock")
                    .font(.subheadline.weight(.medium)).foregroundStyle(SleepPalette.ink)
                Text("按前日 18:00 至当日 12:00 整理，归在结束日；这是整理范围，不代表一直在睡眠。")
                    .font(.caption).foregroundStyle(SleepPalette.muted)
            } }
            if !available.isEmpty {
                if !compact { SectionHeading(title: "夜间健康体征", subtitle: "有记录才展示 · 均值来自实际采样") }
                if compact {
                    Text(selectedKind.title).font(.caption.weight(.medium)).foregroundStyle(SleepPalette.muted)
                } else {
                    Picker("夜间指标", selection: $kind) { ForEach(available) { Text($0.title).tag($0) } }.pickerStyle(.menu)
                        .accessibilityIdentifier("bioNightMetric")
                }
                Chart(samples) { sample in
                    PointMark(x: .value("记录时间", sample.date), y: .value(selectedKind.title, sample.value))
                        .symbolSize(32).foregroundStyle(selectedKind.nightTint)
                }.chartXScale(domain: record.start...record.end)
                    .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) { value in
                        AxisValueLabel { if let date = value.as(Date.self) { Text(record.displayClock(date)).font(.caption2) } }
                    } }
                    .frame(height: 175)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("bioNightChart")
                Text("每个圆点是一条真实采样。没有圆点的时段没有记录，不连接成连续曲线。")
                    .font(.caption).foregroundStyle(SleepPalette.muted).lineLimit(2)
                if !compact {
                if selectedKind == .temperature {
                    Text(VitalKind.temperature.referenceText + "。" + VitalKind.temperature.referenceNote)
                        .font(.caption).foregroundStyle(SleepPalette.muted)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicType.isAccessibilitySize ? 240 : 135), alignment: .leading)], alignment: .leading, spacing: 22) {
                    ForEach(available) { metric in
                        VStack(alignment: .leading, spacing: 7) {
                            Text("平均\(metric.title)").font(.caption).foregroundStyle(SleepPalette.muted)
                            Text((summary.series[metric]?.mean.formatted(.number.precision(.fractionLength(0...1))) ?? "--") + " " + (summary.series[metric]?.unit ?? metric.unit))
                                .font(.title3.weight(.semibold)).foregroundStyle(metric.nightTint)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("\(summary.series[metric]?.count ?? 0) 次采样").font(.caption2).foregroundStyle(SleepPalette.muted)
                        }
                    }
                }
                Text(observation ? "这些是有记录时刻的平均值，采样可能有间断，不能代表整晚持续监测或睡眠期间均值。" : "仅统计已识别睡眠期间的有效采样；未记录的时段不参与平均。")
                    .font(.caption).foregroundStyle(SleepPalette.muted)
                }
            }
            if !compact {
            VStack(alignment: .leading, spacing: 8) {
                Label("睡眠分析进度", systemImage: "waveform.path").font(.subheadline.weight(.semibold))
                Text(observation ? "已收到设备的夜间记录，正在检查睡眠分析所需的数据。" : (night.algorithm.hasPrefix("vendor-local-") ? "已在手机上计算睡眠阶段，新记录同步后会继续更新。" : (night.algorithmResult?.completed == 1 ? "已取得设备睡眠结果。" : "当前为阶段性结果，下次同步时继续更新。")))
                    .font(.caption).foregroundStyle(SleepPalette.muted)
                Text("同步读取 \(night.readAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2).foregroundStyle(SleepPalette.muted)
                Text(algorithm.status(for: night) ?? (observation ? "该日期尚无已确认的睡眠分期结果。" : "此记录的阶段来自设备睡眠分析。"))
                    .font(.caption).foregroundStyle(SleepPalette.muted).accessibilityIdentifier("bioSleepAnalysisStatus")
                if !observation && !record.segments.contains(where: { $0.stage == .rem }) {
                    Text("本晚未返回快速眼动阶段，暂不显示其时长和占比，也不据此判断为零。")
                        .font(.caption).foregroundStyle(SleepPalette.muted)
                }
                Text(BIOLocalSleep.available ? "使用设备的睡眠原始记录和心跳间隔，在手机本地计算睡眠阶段；缺失阶段不按比例补齐。账号数据上传仍由自动同步设置控制。" : "此运行环境未启用本地算法。启用自动同步后，睡眠原始输入经平台提交厂家算法服务，有效结果返回后更新。")
                    .font(.caption2).foregroundStyle(SleepPalette.muted)
            }
            }
        }
    }
}

/// One cached night projection supplies every tile; thumbnails never scan the global store.
struct BIONightMetricGrid: View {
    let record: SleepRecord
    var presentation: BIONightPresentation? = nil
    var expected: [VitalKind] = []
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selected: VitalKind?

    var body: some View {
        let summary = presentation ?? record.nightPresentation
        let kinds = VitalKind.allCases.filter { summary.series[$0] != nil || expected.contains($0) }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 240 : 132))], spacing: 12) {
            ForEach(kinds) { kind in
                if let series = summary.series[kind], let latest = series.samples.last {
                    Button { selected = kind } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Label(latest.metricTitle, systemImage: kind.nightSymbol).font(.caption.weight(.semibold))
                                Spacer(minLength: 0)
                                Image(systemName: "arrow.up.right").font(.caption2)
                            }
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(VitalInsights.number(latest.value)).font(.system(size: 24, weight: .semibold, design: .rounded))
                                Text(latest.displayUnit).font(.caption2)
                            }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
                            BIONightSampleChart(record: record, kind: kind, samples: series.samples, thumbnail: true)
                                .frame(height: 42).accessibilityHidden(true)
                        }.foregroundStyle(kind.nightTint).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                            .background { CanopyCardSurface(tint: kind.nightTint) }
                    }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("nightMetric-" + kind.rawValue)
                        .accessibilityLabel(latest.metricTitle + "，最近值 " + VitalInsights.number(latest.value) + latest.displayUnit + "，查看本晚记录")
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(kind.title, systemImage: kind.nightSymbol).font(.caption.weight(.semibold))
                        Text("—").font(.system(size: 24, weight: .semibold, design: .rounded))
                            .frame(height: 42, alignment: .topLeading)
                    }.foregroundStyle(kind.nightTint).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                        .background { CanopyCardSurface(tint: kind.nightTint) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(kind.title + "，无记录")
                }
            }
        }.sheet(item: $selected) { kind in
            if let series = summary.series[kind] {
                BIONightMetricDetail(record: record, kind: kind, series: series)
            }
        }
    }
}

private struct BIONightSampleChart: View {
    let record: SleepRecord
    let kind: VitalKind
    let samples: [WearableVital]
    var thumbnail = false

    private var displayed: [WearableVital] {
        guard thumbnail, samples.count > 48 else { return samples }
        return stride(from: 0, to: samples.count, by: max(1, samples.count / 47)).map { samples[$0] }
    }
    var body: some View {
        Chart(displayed) { sample in
            PointMark(x: .value("时间", sample.date), y: .value(kind.title, sample.value))
                .symbolSize(thumbnail ? 9 : 28).foregroundStyle(kind.nightTint)
        }.chartXScale(domain: record.start...record.end)
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXAxis {
                if !thumbnail {
                    AxisMarks(values: .automatic(desiredCount: 3)) { value in
                        AxisValueLabel { if let date = value.as(Date.self) { Text(record.displayClock(date)).font(.caption2) } }
                    }
                }
            }
            .chartYAxis { if !thumbnail { AxisMarks(position: .leading) } }
    }
}

struct BIONightMetricDetail: View {
    let record: SleepRecord
    let kind: VitalKind
    let series: BIONightPresentation.Series
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTime: Date?
    private var inspected: WearableVital? {
        guard let selectedTime else { return series.samples.last }
        return series.samples.min { abs($0.date.timeIntervalSince(selectedTime)) < abs($1.date.timeIntervalSince(selectedTime)) }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Label(record.metadata?.externalSource ?? record.source.label, systemImage: kind.nightSymbol)
                        .font(.caption).foregroundStyle(SleepPalette.muted)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(inspected.map { VitalInsights.number($0.value) } ?? "—")
                            .font(.system(size: 40, weight: .semibold, design: .rounded)).foregroundStyle(kind.nightTint)
                        Text(series.unit).font(.subheadline)
                        Spacer(minLength: 0)
                        if let inspected { Text(record.displayClock(inspected.date)).font(.caption.monospacedDigit()) }
                    }
                    BIONightSampleChart(record: record, kind: kind, samples: series.samples)
                        .chartXSelection(value: $selectedTime).frame(height: 240)
                        .accessibilityIdentifier("nightMetricDetailChart")
                    Text("均值 " + VitalInsights.number(series.mean) + " " + series.unit + " · \(series.count) 次采样")
                        .font(.subheadline.weight(.medium))
                    Text(record.hasSleepDuration ? "仅统计已识别睡眠期间的采样，空白时段不补值。" : "夜间观测采样，不代表持续睡眠监测；空白时段不补值。")
                        .font(.caption).foregroundStyle(SleepPalette.muted)
                    Divider()
                    Text(kind.meaning).font(.system(size: 14))
                    Text(kind.referenceText).font(.system(size: 14, weight: .semibold))
                    Text(kind == .hrv && series.unit == "毫秒" ? "HRV 以毫秒记录，建议比较同一设备在相近时段的变化。" : kind.referenceNote)
                        .font(.system(size: 12)).foregroundStyle(SleepPalette.muted)
                }.padding(22).frame(maxWidth: 680).frame(maxWidth: .infinity)
            }.background { CanopyBackdrop() }.foregroundStyle(SleepPalette.ink)
                .navigationTitle(series.samples.last?.metricTitle ?? kind.title).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("关闭") { dismiss() } } }
        }.presentationDragIndicator(.visible)
    }
}

extension VitalKind {
    var nightTint: Color {
        let index: Int
        switch self {
        case .heart: index = 0
        case .oxygen: index = 1
        case .respiration: index = 2
        case .systolic: index = 3
        case .diastolic: index = 4
        case .hrv: index = 5
        case .stress: index = 6
        case .temperature: index = 7
        default: index = 2
        }
        return CanopyTheme.color { $0.chart(index) }
    }
    var nightSymbol: String {
        switch self {
        case .heart: "heart.fill"
        case .oxygen: "drop.fill"
        case .respiration: "lungs.fill"
        case .systolic, .diastolic: "waveform.path.ecg"
        case .hrv: "waveform.path"
        case .temperature: "thermometer.medium"
        case .stress: "leaf.fill"
        default: "circle"
        }
    }
}

struct AutomaticSyncStatusView: View {
    @EnvironmentObject private var sync: AutomaticSyncStore
    @AppStorage("automaticHealthSyncV1") private var enabled = true
    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            if sync.isBusy { ProgressView().controlSize(.small) }
            else { Image(systemName: enabled ? "icloud" : "iphone") }
            Text(enabled ? sync.message : "自动同步已关闭，记录保存在本机")
                .font(.caption).fixedSize(horizontal: false, vertical: true)
        }.foregroundStyle(SleepPalette.muted).accessibilityElement(children: .combine).accessibilityIdentifier("automaticSyncStatus")
    }
}
