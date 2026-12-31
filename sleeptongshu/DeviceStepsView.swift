import SwiftUI
import Charts

struct DeviceStepsSummaryView: View {
    var deviceKey: String? = nil
    var selectedDay: String? = nil
    @EnvironmentObject private var steps: DeviceStepsStore
    @State private var days = 7
    var body: some View {
        if let day = deviceKey == nil && selectedDay == nil ? steps.latest : steps.days(for: deviceKey).first(where: { selectedDay == nil || $0.day == selectedDay }) {
            NavigationLink {
                ScrollView {
                    VStack(spacing: 22) {
                        Picker("时间范围", selection: $days) { Text("近 7 天").tag(7); Text("近 30 天").tag(30) }.pickerStyle(.segmented)
                        AccountStepsSection(days: days, initialSource: .device, initialDevice: deviceKey)
                    }.padding(22)
                }
                    .background { CanopyBackdrop() }.navigationTitle("设备步数").navigationBarTitleDisplayMode(.inline)
            } label: {
                HStack(alignment: .center, spacing: 14) {
                    Image(systemName: "figure.walk").font(.system(size: 26)).foregroundStyle(SleepPalette.teal)
                        .frame(width: 48, height: 56).background(SleepPalette.teal.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 5) {
                        #if DEBUG
                        if ProcessInfo.processInfo.arguments.contains("-ui-testing") {
                            Text("界面测试示例 · 非真实数据").font(.caption2).foregroundStyle(SleepPalette.rose)
                        }
                        #endif
                        Text(day.day == StepDates.format(.now) ? "今日设备步数" : selectedDay != nil ? "当日设备步数" : "最近设备步数").font(.subheadline).foregroundStyle(SleepPalette.muted)
                        (Text(day.steps.formatted()).font(.system(size: 29, weight: .semibold, design: .rounded)) + Text(" 步").font(.caption))
                            .foregroundStyle(SleepPalette.ink).accessibilityIdentifier("deviceStepTotal")
                        Text("\(day.deviceName) · \(day.day)").font(.caption).foregroundStyle(SleepPalette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("读取于 \(day.readAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption2).foregroundStyle(SleepPalette.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(SleepPalette.muted)
                }.padding(.vertical, 8).contentShape(Rectangle())
            }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("openDeviceSteps")
        }
        if let error = steps.saveError { Text(error).font(.caption).foregroundStyle(SleepPalette.rose) }
    }
}

enum StepDisplaySource: Hashable { case device, health }

struct HKBandSignals: View {
    let deviceKey: String
    let model: String
    let selectedDay: String?
    @EnvironmentObject private var store: WearableVitalsStore
    @EnvironmentObject private var steps: DeviceStepsStore
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let readings = store.visibleSamples.filter {
            $0.device == deviceKey && (selectedDay == nil || StepDates.format($0.date) == selectedDay)
        }
        let samples = QCBandSleep.latestReadings(readings, device: deviceKey)
        let pressureCount = samples.first { $0.kind == .stress }.map { latest in
            let day = StepDates.calendar.dateInterval(of: .day, for: latest.date)
            return readings.lazy.filter {
                $0.kind == .stress && $0.date <= latest.date && day?.contains($0.date) == true &&
                    QCBandSleep.accepts(.stress, $0.value)
            }.count
        } ?? 0
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(model + (selectedDay == nil ? " · 最近采样" : " · 当日采样")).font(.subheadline.weight(.semibold))
                Spacer()
                NavigationLink {
                    WearableVitalsView(preferredDevice: deviceKey, preferredName: model)
                } label: {
                    Label("体征记录", systemImage: "waveform.path.ecg").font(.caption).frame(minHeight: 44)
                }.accessibilityIdentifier(model.lowercased() + "VitalHistory")
            }
            if !samples.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 240 : 126), spacing: 12)], spacing: 12) {
                    ForEach(samples) { sample in
                        NavigationLink { HKBandSignalDetail(sample: sample) } label: {
                            reading(sample, pressureCount: pressureCount)
                        }.buttonStyle(GrovePressStyle()).accessibilityIdentifier(model.lowercased() + "Open-" + sample.kind.rawValue)
                    }
                }
            }
            if samples.isEmpty && !steps.days(for: deviceKey).contains(where: { selectedDay == nil || $0.day == selectedDay }) {
                Text("—").foregroundStyle(SleepPalette.muted)
            }
            DeviceStepsSummaryView(deviceKey: deviceKey, selectedDay: selectedDay)
        }
    }

    private func reading(_ sample: WearableVital, pressureCount: Int) -> some View {
        let kind = sample.kind
        let suffix = kind == .stress ? QCBandSleep.pressureBand(sample.value).map { QCBandSleep.pressureBands[$0].label } ?? "" : sample.displayUnit
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(sample.metricTitle, systemImage: kind.nightSymbol).font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                if kind == .stress {
                    Text("当日\(pressureCount)次").font(.caption2).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                Image(systemName: "chevron.right").font(.caption)
            }.foregroundStyle(kind.nightTint)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(VitalInsights.number(sample.value)).font(.system(size: 24, weight: .semibold, design: .rounded))
                    .accessibilityIdentifier(model.lowercased() + "Latest-" + kind.rawValue)
                Text(suffix).font(.caption)
            }.monospacedDigit().foregroundStyle(SleepPalette.ink)
            Text(sample.date.formatted(.dateTime.month().day().hour().minute()))
                .font(.caption).foregroundStyle(SleepPalette.muted)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
            .background(kind.nightTint.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
    }
}

struct HKBandSignalDetail: View {
    let sample: WearableVital
    @EnvironmentObject private var store: WearableVitalsStore
    @State private var period = Calendar.Component.day
    @State private var anchor: Date
    @State private var selected: Date?

    init(sample: WearableVital) {
        self.sample = sample
        _anchor = State(initialValue: sample.date)
    }

    private var calendar: Calendar { StepDates.calendar }
    private var stress: Bool { sample.kind == .stress }
    private var tint: Color { sample.kind.nightTint }
    private var colors: [Color] { [SleepPalette.deep, SleepPalette.teal, SleepPalette.awake, SleepPalette.rose] }

    var body: some View {
        let interval = calendar.dateInterval(of: period, for: anchor)!
        let now = Date.now
        let points = store.visibleSamples.filter {
            $0.device == sample.device && $0.kind == sample.kind && $0.isSkinTemperature == sample.isSkinTemperature && $0.date <= now &&
                $0.date >= interval.start && $0.date < interval.end && QCBandSleep.accepts($0.kind, $0.value)
        }
        ScrollView {
            VStack(spacing: 18) {
                Picker("时间范围", selection: $period) {
                    Text("日").tag(Calendar.Component.day)
                    Text("周").tag(Calendar.Component.weekOfYear)
                    Text("月").tag(Calendar.Component.month)
                }.pickerStyle(.segmented).onChange(of: period) { selected = nil }
                HStack {
                    Button { move(-1, from: interval.start) } label: {
                        Image(systemName: "chevron.left").frame(width: 44, height: 44)
                    }.accessibilityLabel("上一时段")
                    Spacer()
                    Text(period == .day ? StepDates.format(interval.start) :
                         StepDates.format(interval.start) + " 至 " + StepDates.format(interval.end.addingTimeInterval(-1)))
                        .font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
                    Spacer()
                    Button { move(1, from: interval.start) } label: {
                        Image(systemName: "chevron.right").frame(width: 44, height: 44)
                    }.disabled(interval.end > now).accessibilityLabel("下一时段")
                }
                if let last = points.last {
                    let values = points.map(\.value)
                    if sample.kind == .heart && sample.deviceLabel.hasPrefix("KB06") {
                        let resting = points.filter(\.isRestingHeart).count
                        Text("心率记录 \(points.count) 条 · 其中静息 \(resting) 条").font(.caption)
                    }
                    let focus = selected.flatMap { time in
                        points.min { abs($0.date.timeIntervalSince(time)) < abs($1.date.timeIntervalSince(time)) }
                    } ?? last
                    VStack(spacing: 14) {
                        Text(focus.date.formatted(.dateTime.month().day().hour().minute())).font(.caption)
                        if focus.isRestingHeart { Text("静息心率").font(.caption) }
                        HStack(alignment: .firstTextBaseline) {
                            Text(VitalInsights.number(focus.value)).font(.system(size: 44, weight: .semibold, design: .rounded))
                                .foregroundStyle(tint)
                            if stress, let band = QCBandSleep.pressureBand(focus.value) {
                                Text(QCBandSleep.pressureBands[band].label)
                            } else { Text(focus.displayUnit) }
                        }
                        plot(points, interval: interval)
                        HStack {
                            statistic("平均值", values.reduce(0, +) / Double(values.count))
                            statistic("最小值", values.min()!)
                            statistic("最大值", values.max()!)
                        }
                    }.padding(16).background { CanopyCardSurface(tint: tint) }
                    if stress { distribution(values) }
                    Text(sample.kind.meaning).font(.caption).foregroundStyle(SleepPalette.muted)
                } else {
                    ContentUnavailableView("这段时间没有采样", systemImage: sample.kind.nightSymbol)
                }
            }.padding(20).padding(.bottom, 24).frame(maxWidth: 680)
        }.background { CanopyBackdrop() }.foregroundStyle(SleepPalette.ink)
            .navigationTitle(sample.metricTitle).navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar).environment(\.timeZone, calendar.timeZone)
    }

    private func move(_ amount: Int, from start: Date) {
        guard let next = calendar.date(byAdding: period, value: amount, to: start) else { return }
        selected = nil
        anchor = next
    }

    private func statistic(_ title: String, _ value: Double) -> some View {
        VStack(spacing: 6) {
            Text(VitalInsights.number(value)).font(.headline).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(SleepPalette.muted)
        }.frame(maxWidth: .infinity)
    }

    private func plot(_ points: [WearableVital], interval: DateInterval) -> some View {
        let pulseOrOxygen = sample.kind == .heart || sample.kind == .oxygen
        let values = points.map(\.value)
        let upper = values.max() ?? 1
        let margin: Double = sample.kind == .oxygen ? 3 : 10
        let range = pulseOrOxygen
            ? max(0, (values.min() ?? 0) - margin)...min(sample.kind == .oxygen ? 100 : 250, upper + margin)
            : 0...(stress ? 100 : upper * 1.1)
        return Chart {
            ForEach(points) { point in
                if period == .day && !pulseOrOxygen {
                    BarMark(x: .value("时间", point.date), y: .value(sample.kind.title, point.value), width: .fixed(4))
                        .cornerRadius(2).foregroundStyle(tint.gradient)
                } else {
                    PointMark(x: .value("时间", point.date), y: .value(sample.kind.title, point.value))
                        .symbolSize(period == .day ? 30 : 15).foregroundStyle(tint)
                }
            }
            if let selected { RuleMark(x: .value("时间", selected)).foregroundStyle(tint.opacity(0.5)) }
        }.chartXScale(domain: interval.start...interval.end)
            .chartYScale(domain: range)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    if period == .day { AxisValueLabel(format: .dateTime.hour().minute()) }
                    else { AxisValueLabel(format: .dateTime.month().day()) }
                }
            }.chartXSelection(value: $selected).frame(height: 195).accessibilityIdentifier(QCBandSleep.model(sample.deviceLabel).lowercased() + "SignalPlot")
    }

    private func distribution(_ values: [Double]) -> some View {
        let counts = Dictionary(grouping: values.compactMap(QCBandSleep.pressureBand), by: { $0 }).mapValues(\.count)
        let bands = QCBandSleep.pressureBands
        return VStack(alignment: .leading, spacing: 14) {
            Text("压力分布 · \(values.count) 次采样").font(.subheadline.weight(.semibold))
            HStack(spacing: 16) {
                Chart(Array(bands.indices), id: \.self) { index in
                    if let count = counts[index] {
                        SectorMark(angle: .value("采样次数", count), innerRadius: .ratio(0.68), angularInset: 1)
                            .foregroundStyle(colors[index])
                    }
                }.frame(width: 94, height: 94).accessibilityHidden(true)
                VStack(spacing: 10) {
                    ForEach(bands.indices, id: \.self) { index in
                        let band = bands[index]
                        HStack(spacing: 5) {
                            Circle().fill(colors[index]).frame(width: 8, height: 8)
                            Text("\(band.label) \(band.range.lowerBound)–\(band.range.upperBound)")
                            Spacer(minLength: 0)
                            Text((Double(counts[index, default: 0]) / Double(values.count)).formatted(.percent.precision(.fractionLength(0))))
                        }.font(.caption.monospacedDigit())
                    }
                }
            }
        }.padding(16).background { CanopyCardSurface(tint: tint) }.accessibilityIdentifier(QCBandSleep.model(sample.deviceLabel).lowercased() + "StressDistribution")
    }
}

/// Latest point readings have their own dates and never masquerade as night averages.
struct DeviceRecentVitalsView: View {
    var deviceKey: String? = nil
    var selectedDay: String? = nil
    @EnvironmentObject private var store: WearableVitalsStore
    @EnvironmentObject private var steps: DeviceStepsStore
    @Environment(\.dynamicTypeSize) private var dynamicType
    var body: some View {
        let visible = store.visibleSamples
        let device = deviceKey ?? steps.latest?.device ?? visible.last?.device
        let rows = visible.filter { $0.device == device && (selectedDay == nil || StepDates.format($0.date) == selectedDay) }
        let latest = VitalKind.allCases.filter(\.isVisible).compactMap { kind in rows.last { $0.kind == kind } }
        TemperatureTrendView(summary: TemperatureSummary(rows, device: device))
        if !latest.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeading(title: "设备最近体征", subtitle: latest.first?.deviceLabel)
                Text("以下为设备最近一次记录，不代表睡眠期间的平均值。每项日期可能不同。")
                    .font(.caption).foregroundStyle(SleepPalette.muted)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicType.isAccessibilitySize ? 240 : 135), alignment: .leading)], alignment: .leading, spacing: 18) {
                    ForEach(latest) { sample in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(sample.kind.title).font(.caption).foregroundStyle(SleepPalette.muted)
                            Text(sample.value.formatted(.number.precision(.fractionLength(0...1))) + " " + sample.displayUnit)
                                .font(.headline).foregroundStyle(SleepPalette.ink).fixedSize(horizontal: false, vertical: true)
                            Text(sample.date.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(SleepPalette.muted)
                        }
                    }
                }
                NavigationLink { WearableVitalsView(preferredDevice: device) } label: {
                    Label("查看体征趋势", systemImage: "waveform.path.ecg").font(.subheadline.weight(.medium)).frame(minHeight: 44)
                }
            }.accessibilityIdentifier("recentDeviceVitals")
        }
    }
}
