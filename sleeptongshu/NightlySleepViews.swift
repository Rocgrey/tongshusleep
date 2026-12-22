import SwiftUI
import SwiftData
import Charts

/// The same night card is reused by home, tools and notification destinations.
struct TonightSleepCard: View {
    @Query(sort: \SleepRecord.end, order: .reverse) private var records: [SleepRecord]
    @EnvironmentObject private var history: PSQIHistory
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("bedtimeMinute") private var bedtime = 1320
    @AppStorage("wakeMinute") private var wake = 420
    @AppStorage("sleepGoalHours") private var goal = 8.0
    @State private var help: MetricHelp?
    var compact = false
    var embedded = false
    private var advice: NightlyAdvice { NightlySleepPolicy.advice(records: records, assessment: history.entries.first, goal: goal) }
    var body: some View {
        if compact {
            NavigationLink { GoodnightView() } label: {
                HStack(spacing: 18) {
                    SleepScheduleArt(bedtime: bedtime, wake: wake).frame(width: 76, height: 76)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("今晚晚安卡").font(.title3.weight(.semibold))
                        Text(NightlySleepPolicy.clock(bedtime) + " → " + NightlySleepPolicy.clock(wake))
                            .font(.caption.monospacedDigit()).foregroundStyle(SleepPalette.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.right").font(.title3)
                }.foregroundStyle(SleepPalette.ink).padding(embedded ? 0 : 18)
                    .background { if !embedded { CanopyCardSurface() } }
            }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("openTonightCard")
        } else { fullCard }
    }
    private var fullCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("今晚的晚安卡").font(.headline)
                Spacer(minLength: 4)
                Button { help = .init(title: "今晚建议的依据", body: advice.reason) } label: { Image(systemName: "info.circle").frame(width: 44, height: 44) }
                    .accessibilityLabel("今晚建议的依据")
            }
            AnyLayout(typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 18))) {
                SleepScheduleArt(bedtime: bedtime, wake: wake).frame(width: compact ? 92 : 120, height: compact ? 92 : 120)
                VStack(alignment: .leading, spacing: 10) {
                    Label(advice.title, systemImage: advice.practice.symbol).font(compact ? .subheadline.weight(.semibold) : .headline)
                    Label(NightlySleepPolicy.clock(bedtime) + " → " + NightlySleepPolicy.clock(wake), systemImage: "moon.stars")
                        .font(.subheadline.monospacedDigit()).foregroundStyle(SleepPalette.muted)
                    NavigationLink { GoodnightView() } label: { Label("开启今晚", systemImage: "arrow.right").frame(minHeight: 24) }
                        .buttonStyle(GroveButtonStyle(.primary)).accessibilityIdentifier("openTonightCard")
                }
                Spacer(minLength: 0)
            }
        }.foregroundStyle(SleepPalette.ink).padding(embedded ? 0 : 18).background { if !embedded { CanopyCardSurface() } }
            .sheet(item: $help) { MetricHelpSheet(help: $0) }
    }
}

struct SleepScheduleArt: View {
    let bedtime: Int
    let wake: Int
    var body: some View {
        ZStack {
            Circle().stroke(SleepPalette.line, lineWidth: 8)
            Circle().trim(from: 0.08, to: 0.78).stroke(SleepPalette.deep.gradient, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-100))
            Image(systemName: "moon.stars.fill").font(.system(size: 34)).foregroundStyle(SleepPalette.deep)
            Image(systemName: "sun.max.fill").font(.title3).foregroundStyle(SleepPalette.awake)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }.padding(8).accessibilityElement(children: .ignore)
            .accessibilityLabel("计划睡前\(NightlySleepPolicy.clock(bedtime))，起床\(NightlySleepPolicy.clock(wake))；圆环为睡前插画")
    }
}

struct SleepHomeFocus: View {
    var showsDayCard = false
    var embedded = false
    @EnvironmentObject private var phone: PhoneSleepMonitor
    @EnvironmentObject private var routes: AppRoutes
    @Environment(\.scenePhase) private var phase
    @AppStorage("bedtimeMinute") private var bedtime = 1320
    @AppStorage("wakeMinute") private var wake = 420
    @State private var now = Date.now
    var body: some View {
        Group {
            if phone.isRecording || phone.isStarting {
                Button { routes.receive("monitoring") } label: {
                    HStack(spacing: 16) {
                        Image(systemName: "waveform.path").font(.largeTitle).foregroundStyle(SleepPalette.teal)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(phone.isStarting ? "正在准备监测" : "手机监测进行中").font(.headline)
                            Text(phone.isStarting ? "等待准备完成" : "查看与结束监测").font(.caption).foregroundStyle(SleepPalette.muted)
                        }
                        Spacer(); Image(systemName: "arrow.right")
                    }.padding(embedded ? 0 : 20).foregroundStyle(SleepPalette.ink).background { if !embedded { CanopyCardSurface() } }
                }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("homeActiveMonitoring")
            } else if isBedtime || showsDayCard {
                TonightSleepCard(compact: true, embedded: embedded)
            }
        }.onAppear { now = .now }.onChange(of: phase) { _, value in if value == .active { now = .now } }
            .task(id: "\(phase)|\(bedtime)|\(wake)") {
                guard phase == .active else { return }
                // Change only at the next minute boundary, not at animation frame rate.
                while !Task.isCancelled {
                    now = .now
                    do { try await Task.sleep(for: .seconds(60 - now.timeIntervalSince1970.truncatingRemainder(dividingBy: 60))) } catch { return }
                }
            }
    }
    private var isBedtime: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing"), ProcessInfo.processInfo.arguments.contains("-ui-testing-bedtime") { return true }
        #endif
        return NightlySleepPolicy.isBedtime(now: now, bedtimeMinute: bedtime, wakeMinute: wake)
    }
}

/// Retained in view state only; no insert, upload, score or inferred advice.
struct SleepExampleCharts: View {
    var source: SleepDashboardSource = .device
    var trendOnly = false
    var signalsOnly = false
    var days: Int? = nil
    var showsActions = true
    @State private var examples: [SleepRecord] = []
    @State private var range = 7
    @State private var help: MetricHelp?
    @EnvironmentObject private var routes: AppRoutes
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if trendOnly {
                exampleLabel
                SleepTrendChart(records: Array(examples.prefix(days ?? range)), metric: .duration, goal: 8, dayCount: days ?? range)
            } else if signalsOnly, let record = examples.first {
                Label("示例 · 非本人数据", systemImage: "eye").font(.caption).foregroundStyle(SleepPalette.muted)
                HeartRateChart(samples: record.heartSamples)
                    .accessibilityLabel("心率示例图，非本人数据")
            } else if let record = examples.first {
                SleepDashboardCard(identifier: "sleepExampleOverview") {
                    SleepNightRatingView(rating: nil, isExample: true)
                    Text("一晚概览").font(.headline)
                    exampleLabel
                    Text(source.label + " · 等待真实记录").font(.caption).foregroundStyle(SleepPalette.muted)
                        .accessibilityIdentifier("sleepExampleSource")
                    StageTimeline(record: record, prominent: true)
                    SleepStageBalance(record: record, diameter: 144)
                    if showsActions {
                        if source == .health { SystemHealthReadButton() }
                        else { connectButton }
                    }
                }
                SleepDashboardCard(identifier: "sleepExampleSignals") {
                    Text("身体信号").font(.headline)
                    Label("心率示例 · 非本人数据", systemImage: "eye").font(.caption).foregroundStyle(SleepPalette.muted)
                    HeartRateChart(samples: record.heartSamples)
                }
                SleepDashboardCard(identifier: "sleepExampleTrend") {
                    HStack {
                        Text("睡眠趋势").font(.headline)
                        Spacer()
                        Picker("示例趋势范围", selection: $range) { Text("7天").tag(7); Text("30天").tag(30) }
                            .pickerStyle(.segmented).frame(maxWidth: 150).accessibilityIdentifier("exampleTrendRange")
                    }
                    Label("示例 · 非本人数据", systemImage: "eye").font(.caption).foregroundStyle(SleepPalette.muted)
                    SleepTrendChart(records: Array(examples.prefix(range)), metric: .duration, goal: 8, dayCount: range)
                }
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier(trendOnly ? "sleepExampleTrendOnly" : signalsOnly ? "sleepExampleSignalsOnly" : "sleepExampleCharts")
            // These transient sample objects are never inserted into a model context or passed to a store.
            .task { if examples.isEmpty { examples = SampleSleepRecords.makeMonth() } }
            .sheet(item: $help) { MetricHelpSheet(help: $0) }
    }
    private var exampleLabel: some View {
        HStack {
            Label("示例图 · 非本人数据", systemImage: "eye").font(.subheadline.weight(.semibold)).foregroundStyle(SleepPalette.ink)
            Spacer(minLength: 0)
            Button {
                help = .init(title: "图表预览", body: "以下阶段、心率与趋势均为模拟，仅展示图表样式。没有写入本地健康记录，不参与身体年龄、统计、睡前建议或上传。设备记录、系统健康和全部记录分别检查是否有真实记录，有记录后自动替换示例。只返回卧床、未分期睡眠或夜间观测时，展示实际内容，不补造阶段。连接蓝牙不代表已有系统健康数据，需要配套 App 实际写入 Apple 健康。")
            } label: { Image(systemName: "info.circle").frame(width: 44, height: 44) }.accessibilityLabel("示例图说明")
        }
    }
    private var connectButton: some View {
        Button { routes.receive("monitoring") } label: {
            Label("连接设备", systemImage: "sensor.fill").font(.caption).frame(minHeight: 44)
        }.accessibilityIdentifier("exampleConnectDevice")
    }
}

/// Optional visual explanation of a questionnaire history, never an invented PSQI result.
struct AssessmentExampleChart: View {
    private let scores = [13, 12, 10, 11, 9, 8]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("复测趋势示例 · 非你的得分", systemImage: "eye").font(.caption).foregroundStyle(SleepPalette.muted)
            Chart(Array(scores.enumerated()), id: \.offset) { point in
                AreaMark(x: .value("示例复测", point.offset + 1), yStart: .value("基线", 0), yEnd: .value("示例分数", point.element))
                    .foregroundStyle(SleepPalette.deep.opacity(0.12))
                LineMark(x: .value("示例复测", point.offset + 1), y: .value("示例分数", point.element))
                    .foregroundStyle(SleepPalette.deep).lineStyle(.init(lineWidth: 3)).interpolationMethod(.monotone)
                PointMark(x: .value("示例复测", point.offset + 1), y: .value("示例分数", point.element)).foregroundStyle(SleepPalette.deep)
            }.chartYScale(domain: 0...21).chartXAxis(.hidden).frame(height: 130)
                .accessibilityLabel("模拟复测曲线，仅展示样式，不代表你的分数或保证改善")
        }.accessibilityIdentifier("assessmentExampleChart")
    }
}

struct NightlyPracticeDestination: View {
    let practice: GrovePractice
    var body: some View {
        switch practice {
        case .breathing: BreathingView()
        case .noise: WhiteNoiseView(initialNeed: .nightWaking)
        case .goodnight: SleepEveningGuide()
        }
    }
}

struct SleepEveningGuide: View {
    @State private var selectedTip: EveningTip?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                ContentCover(name: "kepu-02", ratio: 2)
                Text("给今晚一个好收尾").font(.title2.bold())
                tip("调暗灯光", "lightbulb.min.fill", "睡前 30–60 分钟，逐渐降低室内灯光亮度。\n\n· 关闭明亮的顶灯\n· 使用柔和的暖色灯光\n· 减少强光刺激")
                tip("放下屏幕", "iphone.slash", "减少让自己兴奋或不停滑动的内容，给休息留一点过渡时间。")
                tip("困了再休息", "moon.stars.fill", "不用追赶入睡，也不必反复看时间。如果躺着越来越烦躁，可以先做一件安静的事，感觉困倦后再休息。")
                NavigationLink { BreathingView() } label: { Label("跟着呼吸放松", systemImage: "wind").frame(maxWidth: .infinity) }.buttonStyle(GroveButtonStyle(.primary))
            }.padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }.background { CanopyBackdrop() }.navigationTitle("睡前小习惯").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
            .sheet(item: $selectedTip) { tip in EveningTipSheet(tip: tip) }
    }
    private func tip(_ title: String, _ icon: String, _ body: String) -> some View {
        Button { selectedTip = EveningTip(title: title, symbol: icon, body: body) } label: {
            HStack(spacing: 18) {
                Image(systemName: icon).font(.title).foregroundStyle(SleepPalette.deep).frame(width: 50, height: 54)
                Text(title).font(.headline); Spacer(); Image(systemName: "info.circle")
            }.foregroundStyle(SleepPalette.ink).padding(12).background { CanopyCardSurface() }
        }.buttonStyle(GrovePressStyle())
    }
}

private struct EveningTip: Identifiable {
    let title: String
    let symbol: String
    let body: String
    var id: String { title }
}

private struct EveningTipSheet: View {
    let tip: EveningTip
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Image(systemName: tip.symbol).font(.title2).foregroundStyle(SleepPalette.teal)
                        .frame(width: 44, height: 44).background(SleepPalette.teal.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                    Text(tip.title).font(.title3.bold())
                    Spacer(minLength: 4)
                    Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }.accessibilityLabel("关闭说明")
                }
                Text(tip.body).font(.body).foregroundStyle(SleepPalette.ink).lineSpacing(6)
                Text("通用睡前习惯 · 科普参考，非诊断").font(.caption).foregroundStyle(SleepPalette.muted)
            }.padding(24)
        }.background { CanopyBackdrop() }
            .safeAreaInset(edge: .bottom) {
                Button("知道了") { dismiss() }.buttonStyle(GroveButtonStyle(.primary)).frame(maxWidth: .infinity).padding(20)
            }
            .presentationDetents([.medium]).presentationDragIndicator(.visible)
    }
}
