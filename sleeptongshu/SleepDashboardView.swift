import SwiftUI
import SwiftData

struct SleepDashboardView: View {
    var isSelected = true
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var routes: AppRoutes
    @EnvironmentObject private var health: HealthOverviewStore
    @EnvironmentObject private var deviceSteps: DeviceStepsStore
    @EnvironmentObject private var deviceVitals: WearableVitalsStore
    @EnvironmentObject private var scanner: RingScanner
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Query(sort: \SleepRecord.end, order: .reverse) private var storedRecords: [SleepRecord]
    @State private var sourceOverride: SleepDashboardSource?
    private var source: SleepDashboardSource {
        if sourceOverride == nil, scanner.dashboardDeviceKey != nil { return .device }
        return sourceOverride ?? (storedRecords.allSatisfy { $0.source == .sample } && health.snapshot?.sleepReadAt == nil ? .device : SleepDashboardSource.preferred(records: storedRecords, hasDeviceData: !deviceSteps.rows.isEmpty || !deviceVitals.visibleSamples.isEmpty, hasReadHealth: health.snapshot?.sleepReadAt != nil))
    }
    @State private var selectedID: UUID?
    @State private var selectedDate: Date?
    @State private var calendarDate = Date.now
    @State private var showsHistory = false
    @State private var showsEditor = false
    @State private var help: MetricHelp?
    @State private var nightMetric: VitalKind?
    @State private var interpretation: SleepRecord?
    @State private var module: GroveModule?
    @State private var trendDays = 7
    @AppStorage("sleepGoalHours") private var goal = 8.0

    private func selectedRecord(in records: [SleepRecord], source: SleepDashboardSource) -> SleepRecord? {
        records.first { $0.id == selectedID }
            ?? (source == .health ? records.first(where: \.hasSleepDuration) : nil)
            ?? records.first { $0.source != .sample } ?? records.first
    }

    var body: some View {
        let source = self.source
        let deviceKey = source == .device ? scanner.dashboardDeviceKey : nil
        let records = source.records(storedRecords, connectedKB09: scanner.kb09Key, connectedHKBand: scanner.hkBandKey)
        let matching = selectedDate.map { date in records.filter { Calendar.current.isDate($0.day, inSameDayAs: date) } } ?? records
        let selected = selectedRecord(in: matching, source: source)
        let chosenDay = selectedDate.map { $0.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()) }
        let hkBand = bandSignalSource(for: selected, source: source)
        let selectedIndex = records.firstIndex { $0.id == selected?.id } ?? 0
        let systemSleepSelected = source == .health
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    brandHeader
                    AnyLayout(dynamicType.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 4))) {
                        sourceMenu(source)
                        if let record = selected {
                            dateNavigation(record, records: records, selectedIndex: selectedIndex)
                        } else {
                            Spacer(minLength: 0)
                            calendarButton(selectedDate)
                        }
                    }.accessibilityElement(children: .contain).accessibilityIdentifier("sleepCompactControls")
                    if let record = selected {
                        SleepDashboardCard(identifier: "sleepOverviewCard") {
                            SleepNightRatingView(rating: SleepNightRating(record: record))
                                HStack {
                                    Text("一晚概览").font(.headline)
                                    Spacer(minLength: 8)
                                    SourceTag(source: record.source)
                                }.accessibilityElement(children: .contain)
                                    .accessibilityIdentifier(record.hasStages ? "sleepStageHero" : "sleepSourceHeading")
                            if let name = record.metadata?.externalSource {
                                Text(name).font(.caption).foregroundStyle(SleepPalette.muted).lineLimit(2)
                            }
                            if record.hasStages {
                                StageTimeline(record: record, prominent: true).id(record.id)
                            }
                            overview(record)
                            stages(record)
                        }
                        Button { interpretation = record } label: {
                            HStack(spacing: 10) {
                                CanopyBlockIcon(kind: 1).frame(width: 38, height: 38)
                                Text("解读").font(.subheadline.weight(.semibold))
                                Image(systemName: "arrow.up.right").font(.caption)
                            }.foregroundStyle(SleepPalette.ink).frame(minHeight: 44)
                        }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("sleepInterpretation")
                        SleepDashboardCard(identifier: "sleepSignalsCard") {
                            let history = QCBandSleep.nightSignals(record: record, samples: deviceVitals.samples)
                            let signals = history ?? record.nightPresentation
                            let day = chosenDay ?? (selectedID == record.id ? StepDates.format(record.end) : nil)
                            vitals(record, signals: signals, hasDeviceHistory: history != nil)
                            if let hkBand {
                                HKBandSignals(deviceKey: hkBand.key, model: hkBand.model, selectedDay: day)
                            }
                            moreVitals(hkBand, day: day, record: record, signals: signals)
                        }
                        trendCard(record, records: records)
                    } else if NightlySleepPolicy.showsExample(source: source, records: matching) {
                        SleepDashboardCard(identifier: "sleepOverviewCard") {
                            SleepNightRatingView(rating: nil)
                            Text("一晚概览").font(.headline)
                            missingChart
                            if deviceKey != nil {
                                Label(scanner.connectedName ?? "手环", systemImage: "applewatch")
                                    .font(.subheadline.weight(.semibold)).accessibilityIdentifier(hkBand == nil ? "kb09SleepSource" : (hkBand?.model ?? scanner.hkModel).lowercased() + "SleepSource")
                                Text(scanner.isReadingKB09 || scanner.kb09NeedsBinding ? scanner.status : (selectedDate == nil ? "这台手环还没有同步到睡眠记录" : "当天暂无睡眠记录"))
                                    .font(.caption).foregroundStyle(SleepPalette.muted)
                            } else if source == .health { SystemHealthReadButton() }
                            else {
                                Button { routes.receive("monitoring") } label: {
                                    Label("连接设备", systemImage: "sensor.fill").font(.caption).frame(minHeight: 44)
                                }.accessibilityIdentifier("exampleConnectDevice")
                            }
                        }
                        SleepDashboardCard(identifier: "sleepSignalsCard") {
                            Text("身体信号").font(.headline)
                            if let hkBand {
                                HKBandSignals(deviceKey: hkBand.key, model: hkBand.model, selectedDay: chosenDay)
                                moreVitals(hkBand, day: chosenDay)
                            }
                            else { missingChart }
                        }
                        trendCard(nil, records: records)
                        Button { showsEditor = true } label: { Label("添加记录", systemImage: "plus").font(.subheadline).frame(minHeight: 44) }
                            .buttonStyle(GrovePressStyle()).accessibilityIdentifier("addSleepBelowExample")
                    }
                    SleepDashboardCard(identifier: "sleepEntryCard") {
                        GroveSleepShortcuts(module: $module)
                        HomeContentView()
                    }
                    if hkBand == nil || deviceKey == nil {
                        DisclosureGroup("活动") {
                            if hkBand == nil {
                                DeviceStepsSummaryView(deviceKey: deviceKey, selectedDay: chosenDay)
                                if !systemSleepSelected { DeviceRecentVitalsView(deviceKey: deviceKey, selectedDay: chosenDay) }
                            }
                            if deviceKey == nil { GroveHealthSummary() }
                            if let deviceKey, !deviceSteps.rows.contains(where: { $0.device == deviceKey }),
                               !deviceVitals.visibleSamples.contains(where: { $0.device == deviceKey }) {
                                Text("KB09 暂无步数或体征记录").font(.caption).foregroundStyle(SleepPalette.muted)
                            }
                        }.font(.subheadline).accessibilityElement(children: .contain).accessibilityIdentifier("sleepActivity")
                    }
                    DisclosureGroup("同步状态") {
                        SystemSleepImportView(showsReadButton: !(source == .health && selected == nil)).padding(.top, 12)
                        if let record = selected, record.source == .healthKit { SystemSleepSourceView(record: record) }
                        AutomaticSyncStatusView()
                    }.font(.subheadline).accessibilityElement(children: .contain).accessibilityIdentifier("sleepSyncStatus")
                }.padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 26)
                    .frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            .background { CanopyBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .task {
                await health.refreshSleepIfNeeded(in: context)
            }
            .task(id: "\(isSelected)|\(routes.deliveryID)|\(routes.target ?? "")") {
                guard isSelected, routes.target == "sleep-summary" else { return }
                let target: SleepDashboardSource = scanner.dashboardDeviceKey == nil ? .all : .device
                let latest = target.records(storedRecords, connectedKB09: scanner.kb09Key, connectedHKBand: scanner.hkBandKey).first(where: \.hasSleepDuration)
                sourceOverride = latest == nil ? .device : target
                selectedID = latest?.id
                selectedDate = nil
                showsHistory = false
                routes.target = nil
            }
            .onChange(of: scanner.dashboardDeviceKey) { _, key in
                if key != nil { sourceOverride = nil; selectedID = nil; selectedDate = nil; interpretation = nil }
            }
            .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await health.refreshSleepIfNeeded(in: context) } } }
            .sheet(isPresented: $showsEditor) { SleepEditorView() }
            .sheet(item: $help) { MetricHelpSheet(help: $0) }
            .sheet(item: $interpretation) { record in
                if let phone = record.metadata?.phone {
                    NavigationStack {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 20) {
                                Text(analysisText(record)).font(.system(size: 14)).foregroundStyle(SleepPalette.muted)
                                PhoneReportView(night: phone)
                            }.padding(20)
                        }.background { CanopyBackdrop() }.navigationTitle("这一晚的解读")
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("关闭") { interpretation = nil } } }
                    }
                } else { MetricHelpSheet(help: MetricHelp(title: "这一晚的解读", body: analysisText(record))) }
            }
            .sheet(item: $module) { GroveModuleContent(module: $0) }
            .sheet(isPresented: $showsHistory) {
                NavigationStack {
                    List {
                        DatePicker("选择日期", selection: $calendarDate, in: ...Date.now, displayedComponents: .date)
                            .datePickerStyle(.graphical).tint(SleepPalette.teal)
                        let nights = records.filter { Calendar.current.isDate($0.day, inSameDayAs: calendarDate) }
                        if nights.isEmpty { Text("当天暂无睡眠记录").foregroundStyle(.secondary) }
                        ForEach(nights) { record in
                            Button { chooseDate(record) } label: { RecordRow(record: record) }
                                .buttonStyle(GrovePressStyle())
                        }
                        Button("返回最近记录") { selectedDate = nil; selectedID = nil; showsHistory = false }
                    }
                    .navigationTitle("睡眠记录").navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("关闭") { showsHistory = false } }
                        ToolbarItem(placement: .confirmationAction) { Button("查看") { chooseDate(nil) } }
                    }
                }.presentationDragIndicator(.visible)
            }
        }
    }

    @ViewBuilder private func moreVitals(_ band: (key: String, model: String)?, day: String?,
                                         record: SleepRecord? = nil, signals: BIONightPresentation? = nil) -> some View {
        let expectsHKBand = record?.metadata?.externalID?.hasPrefix("qcband:") == true
        let showGrid = expectsHKBand || signals?.available.isEmpty == false
        let temperature = band?.model == "KB06" && signals?.series[.temperature] == nil
            ? deviceVitals.visibleSamples.last {
                $0.device == band?.key && $0.kind == .temperature && $0.kind.accepts($0.value) &&
                    $0.date <= .now && (day == nil || StepDates.format($0.date) == day)
            } : nil
        if showGrid || temperature != nil {
            DisclosureGroup("更多体征") {
                if showGrid, let record, let signals {
                    BIONightMetricGrid(record: record, presentation: signals, expected: expectsHKBand ? [.heart, .hrv] : [])
                        .id(record.id).padding(.top, 12)
                }
                if let temperature {
                    NavigationLink { HKBandSignalDetail(sample: temperature) } label: {
                        HStack {
                            Label(temperature.metricTitle, systemImage: temperature.kind.nightSymbol)
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text(VitalInsights.number(temperature.value) + temperature.displayUnit)
                                Text(temperature.date.formatted(.dateTime.month().day().hour().minute())).font(.caption)
                            }
                            Image(systemName: "chevron.right").font(.caption)
                        }.foregroundStyle(temperature.kind.nightTint).padding(.vertical, 8)
                    }.buttonStyle(GrovePressStyle())
                }
            }.font(.subheadline).accessibilityIdentifier("sleepMoreVitals")
        }
    }

    private func bandSignalSource(for record: SleepRecord?, source: SleepDashboardSource) -> (key: String, model: String)? {
        guard source != .health else { return nil }
        if let record {
            if record.metadata?.externalID?.hasPrefix("kb06:") == true {
                return QCBandSleep.deviceKey(record.metadata?.externalID).map { ($0, "KB06") }
            }
            guard record.metadata?.externalID?.hasPrefix("qcband:") == true else { return nil }
            return QCBandSleep.deviceKey(record.metadata?.externalID).map { ($0, QCBandSleep.model(record.metadata?.externalSource)) }
        }
        if let key = scanner.kb09Key, scanner.kbModel == "KB06" { return (key, scanner.kbModel) }
        if scanner.dashboardDeviceKey != nil { return scanner.hkBandKey.map { ($0, scanner.hkModel) } }
        if let last = deviceSteps.latest {
            let family = DevicePresentation.family(last.deviceName)
            if family.isHKBand || family == .kb06 { return (last.device, family.title) }
        }
        if let last = deviceVitals.visibleSamples.last {
            let family = DevicePresentation.family(last.deviceLabel)
            if family.isHKBand || family == .kb06 { return (last.device, family.title) }
        }
        return nil
    }

    private var brandHeader: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("晚上好").font(.system(size: 25, weight: .bold, design: .rounded)).foregroundStyle(SleepPalette.ink)
            }
            Spacer(minLength: 8)
            Button { showsEditor = true } label: {
                Image(systemName: "plus").font(.system(size: 18, weight: .medium))
                    .frame(width: 42, height: 42).background(SleepPalette.surface, in: Circle())
            }.accessibilityLabel("添加睡眠记录").accessibilityIdentifier("addSleep")
        }
    }

    private func sourceMenu(_ source: SleepDashboardSource) -> some View {
        Menu {
            ForEach(SleepDashboardSource.allCases, id: \.self) { item in
                Button { sourceOverride = item; selectedID = nil; selectedDate = nil } label: {
                    if item == source { Label(item.label, systemImage: "checkmark") } else { Text(item.label) }
                }.accessibilityIdentifier("sleepSource-" + item.rawValue)
            }
        } label: {
            HStack(spacing: 4) { Text(source.label); Image(systemName: "chevron.down").font(.caption2) }
                .font(.subheadline.weight(.medium)).frame(minHeight: 44)
        }.accessibilityLabel("睡眠来源").accessibilityValue(source.label).accessibilityIdentifier("sleepDashboardSource")
    }

    private func chooseDate(_ record: SleepRecord?) {
        selectedDate = record?.day ?? calendarDate
        selectedID = record?.id
        showsHistory = false
    }

    private func calendarButton(_ date: Date?) -> some View {
        Button {
            calendarDate = min(date ?? .now, .now)
            showsHistory = true
        } label: {
            Label(date?.formatted(.dateTime.month().day()) ?? "选择日期", systemImage: "calendar")
                .font(.subheadline.weight(.semibold)).frame(minHeight: 44).contentShape(Rectangle())
        }.accessibilityLabel("选择睡眠日期").accessibilityIdentifier("sleepDatePicker")
    }

    private func dateNavigation(_ record: SleepRecord, records: [SleepRecord], selectedIndex: Int) -> some View {
        HStack(spacing: 0) {
            Button { chooseDate(records[selectedIndex + 1]) } label: {
                Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold)).frame(width: 44, height: 44)
            }.disabled(selectedIndex + 1 >= records.count).accessibilityLabel("上一晚")
            Spacer(minLength: 0)
            calendarButton(record.day)
            Spacer(minLength: 0)
            Button { chooseDate(records[selectedIndex - 1]) } label: {
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).frame(width: 44, height: 44)
            }.disabled(selectedIndex == 0).accessibilityLabel("下一晚")
        }.foregroundStyle(SleepPalette.ink)
    }

    private func overview(_ record: SleepRecord) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(record.source == .phone ? "估算睡眠时长" : "总睡眠时长").font(.caption).foregroundStyle(SleepPalette.muted)
                    if record.hasSleepDuration {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text("\(record.asleepMinutes / 60)").font(.system(size: 40, weight: .semibold, design: .rounded))
                            Text("小时").font(.caption)
                            Text("\(record.asleepMinutes % 60)").font(.system(size: 40, weight: .semibold, design: .rounded))
                            Text("分").font(.caption)
                        }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                            .accessibilityElement(children: .ignore).accessibilityLabel(SleepRecord.durationText(record.asleepMinutes))
                            .accessibilityIdentifier("totalSleepDuration")
                    } else {
                        Text(record.onlyInBed ? "仅有卧床记录" : record.metadata?.bioNight != nil ? "夜间观测" : "待估算").font(.headline)
                    }
                }
                Spacer(minLength: 4)
                if record.hasSleepDuration {
                    let progress = Double(record.asleepMinutes) / max(1, goal * 60)
                    ZStack {
                        Circle().stroke(SleepPalette.line, lineWidth: 7)
                        Circle().trim(from: 0, to: min(1, progress)).stroke(SleepPalette.teal, style: StrokeStyle(lineWidth: 7, lineCap: .round)).rotationEffect(.degrees(-90))
                        VStack(spacing: 4) {
                            Image(systemName: "moon.fill")
                            Text("时长目标").font(.caption2)
                        }.foregroundStyle(SleepPalette.teal)
                    }.frame(width: 70, height: 70)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("睡眠时长目标完成 \(Int(progress * 100))%，不是睡眠评分")
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicType.isAccessibilitySize ? 240 : 80), alignment: .leading)], alignment: .leading, spacing: 14) {
                timeValue("入睡", value: record.source == .phone ? record.metadata?.phone?.estimatedOnset.map(record.displayClock) ?? "—" : record.sleepOnset.map(record.displayClock) ?? "—", symbol: "moon.fill")
                timeValue("结束", value: record.sleepEnd.map(record.displayClock) ?? "—", symbol: "sun.max.fill")
                Button { help = SleepMetricGuide.efficiency(record) } label: {
                    timeValue("效率", value: record.efficiency.map { "\($0)%" } ?? "—", symbol: "leaf.fill")
                }.buttonStyle(GrovePressStyle()).accessibilityLabel("睡眠效率说明")
            }
            Button { help = SleepMetricGuide.stage(.awake, record: record) } label: {
                Label("夜醒 " + (record.awakenings.map { "\($0) 次" } ?? "—"), systemImage: "eye")
                    .font(.caption).foregroundStyle(SleepPalette.muted).frame(minHeight: 44)
            }.buttonStyle(GrovePressStyle()).accessibilityLabel("夜间清醒次数与说明")
        }.foregroundStyle(SleepPalette.ink)
    }

    private func timeValue(_ title: String, value: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol).font(.caption).foregroundStyle(SleepPalette.muted)
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
        }.frame(minHeight: 44)
    }

    private func stages(_ record: SleepRecord) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("睡眠分期").font(.subheadline.weight(.semibold))
                Spacer()
                Button { help = SleepMetricGuide.stages(record) } label: { Image(systemName: "info.circle").frame(width: 44, height: 44) }
                    .accessibilityLabel("睡眠阶段说明")
            }
            if record.hasStages {
                AnyLayout(dynamicType.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(spacing: 16))) {
                    SleepStageBalance(record: record, showsLegend: false, diameter: 144).id(record.id)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicType.isAccessibilitySize ? 200 : 70), alignment: .leading)], spacing: 10) {
                        ForEach([SleepStage.deep, .light, .rem, .awake]) { stage in
                            Button { help = SleepMetricGuide.stage(stage, record: record) } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 4) { Circle().fill(stage.color).frame(width: 6, height: 6); Text(stage == .rem ? "REM" : stage.label).font(.caption) }
                                    Text(stageValue(stage, record: record)).font(.subheadline.weight(.semibold)).monospacedDigit()
                                }.foregroundStyle(SleepPalette.ink).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            }.buttonStyle(GrovePressStyle()).accessibilityLabel(stage.label + "说明")
                        }
                    }
                }
            } else if record.hasSleepDuration {
                Label("未分期睡眠", systemImage: "moon.fill").font(.subheadline).foregroundStyle(SleepPalette.muted)
            }
        }
    }

    private func stageValue(_ stage: SleepStage, record: SleepRecord) -> String {
        let reportsObservedStagesOnly = record.source == .healthKit || record.metadata?.bioNight != nil ||
            record.metadata?.externalID?.hasPrefix("qcband:") == true || record.metadata?.externalID?.hasPrefix("kb09:") == true || record.metadata?.externalID?.hasPrefix("kb06:") == true
        let unavailable = stage == .awake && record.awakeMinutes == nil ||
            reportsObservedStagesOnly && !record.segments.contains { $0.stage == stage }
        return unavailable ? "—" : "\(record.minutes(stage)) 分"
    }

    private var missingChart: some View {
        Text("—").font(.title3).foregroundStyle(SleepPalette.muted)
            .frame(maxWidth: .infinity, minHeight: 48).accessibilityLabel("无记录")
            .accessibilityIdentifier("sleepMissingChart")
    }

    private func vitals(_ record: SleepRecord, signals: BIONightPresentation, hasDeviceHistory: Bool) -> some View {
        let hkBand = record.metadata?.externalID?.hasPrefix("qcband:") == true || record.metadata?.externalID?.hasPrefix("kb06:") == true
        let heart = signals.series[.heart]?.samples.map { HeartSample(date: $0.date, bpm: $0.value) } ?? record.heartSamples
        return VStack(alignment: .leading, spacing: 16) {
            Text("身体信号").font(.headline)
            if let night = record.metadata?.bioNight, !record.nightPresentation.available.isEmpty {
                BIONightView(record: record, night: night, compact: true).id(record.id)
            } else if heart.count > 1 || (!hkBand && !heart.isEmpty) {
                HeartRateChart(samples: heart).id(record.id)
            } else if !hkBand {
                missingChart
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicType.isAccessibilitySize ? 240 : 80), alignment: .leading)], alignment: .leading, spacing: 14) {
                if !hkBand || !heart.isEmpty {
                    metric("平均心率", value: (signals.series[.heart]?.mean ?? record.averageHeartRate).map { String(format: "%.0f", $0) } ?? "—", unit: "次/分", icon: "heart.fill", color: SleepPalette.rose,
                        explanation: "来自本晚实际采样。已确认分期时仅统计睡着区间；只有夜间观测时为观测区间采样均值，不代表持续睡眠监测。未记录的时段不补值。",
                        detail: hkBand && signals.series[.heart] != nil ? .heart : nil)
                }
                if !hasDeviceHistory || signals.series[.oxygen] != nil {
                    metric("平均血氧", value: (signals.series[.oxygen]?.mean ?? record.averageSpO2).map { String(format: "%.1f", $0) } ?? "—", unit: "%", icon: "drop.fill", color: VitalKind.oxygen.nightTint,
                        explanation: "来自本晚实际采样，只有夜间观测时不是睡眠期间均值。佩戴、动作和传感器贴合会影响结果，均值不代表所有瞬时波动。",
                        detail: hkBand && signals.series[.oxygen] != nil ? .oxygen : nil)
                }
                if !hkBand {
                    metric("呼吸率", value: (signals.series[.respiration]?.mean ?? record.averageRespiratoryRate).map { String(format: "%.1f", $0) } ?? "—", unit: "次/分", icon: "lungs.fill", color: VitalKind.respiration.nightTint,
                        explanation: "来自本晚实际呼吸率记录。已确认分期时按睡着区间统计；仅有夜间观测时为观测区间均值。缺失数据不补值，不从心率推算呼吸率。")
                }
            }
        }.sheet(item: $nightMetric) { kind in
            if let series = signals.series[kind] {
                BIONightMetricDetail(record: record, kind: kind, series: series)
            }
        }
    }

    private func metric(_ title: String, value: String, unit: String, icon: String, color: Color, explanation: String, detail: VitalKind? = nil) -> some View {
        Button {
            if let detail { nightMetric = detail }
            else { help = MetricHelp(title: title, body: explanation) }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 4) {
                    Label(title, systemImage: icon)
                    if detail != nil { Image(systemName: "chevron.right").font(.caption2) }
                }.font(.caption.weight(.semibold)).foregroundStyle(color)
                Text(value + (value == "—" ? "" : " " + unit)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(SleepPalette.ink)
            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }.buttonStyle(GrovePressStyle()).accessibilityLabel("\(title)，\(value)\(unit)，" + (detail == nil ? "查看说明" : "查看本晚记录"))
    }

    private func trendCard(_ record: SleepRecord?, records: [SleepRecord]) -> some View {
        let cutoff = Calendar.current.date(byAdding: .day, value: 1 - trendDays, to: Calendar.current.startOfDay(for: .now)) ?? .now
        let trend = record.map { selected in
            records.filter { $0.seriesKey == selected.seriesKey && $0.isVisible && $0.day >= cutoff && $0.end <= .now && $0.hasSleepDuration }
        } ?? []
        return SleepDashboardCard(identifier: "sleepTrendCard") {
            HStack {
                Text("睡眠趋势").font(.headline)
                Spacer()
                Button {
                    help = MetricHelp(title: "睡眠趋势说明", body: "只统计当前所选记录的同一来源，日期按睡眠结束日整理；同一天的午睡保留并合计时长，不把不同来源重叠的睡眠相加。缺少时长的记录不参与统计。")
                } label: { Image(systemName: "info.circle").frame(width: 44, height: 44) }.accessibilityLabel("首页趋势说明")
            }
            Picker("首页趋势范围", selection: $trendDays) { Text("近 7 天").tag(7); Text("近 30 天").tag(30) }
                .pickerStyle(.segmented).accessibilityIdentifier("homeTrendRange")
            if trend.isEmpty {
                missingChart
            } else {
                SleepTrendChart(records: trend, metric: .duration, goal: goal, dayCount: trendDays).accessibilityIdentifier("sleepRealTrend")
            }
        }
    }

    private func analysisText(_ record: SleepRecord) -> String {
        var text: String
        if record.hasSleepDuration {
            text = "\(record.source == .phone ? "手机信号估算约" : "这一晚睡了") \(SleepRecord.durationText(record.asleepMinutes))。\(record.asleepMinutes >= 420 ? "多数成年人可参考每晚 7–9 小时，再结合白天精神状态调整。" : "可以尝试把睡前准备提前一些，观察连续几天的变化。")"
        } else {
            text = record.onlyInBed ? "仅有卧床记录，不能据此判断入睡时间、睡眠时长或睡眠阶段。" : "本次仅记录采集时段与环境信号，暂不能判断睡眠时长或睡眠质量。建议按监测页面的摆放提示完成整晚采集。"
        }
        if let share = record.deepShare { text += "\n\n深睡占比 \(share)%：深睡时间 ÷ 睡着的总时间。每晚有所不同，连续几晚一起看更有用。" }
        if !record.note.isEmpty { text += "\n\n备注：" + record.note }
        return text + "\n\n体征与睡眠阶段供个人观察，不用于医疗诊断。"
    }
}

struct RecordRow: View {
    let record: SleepRecord
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "moon.fill").foregroundStyle(SleepPalette.deep).frame(width: 34, height: 34)
                .background(SleepPalette.deep.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 5) {
                Text(record.day.formatted(.dateTime.month().day().weekday(.abbreviated))).font(.system(size: 13, weight: .medium))
                Text("\(record.displayClock(record.start)) – \(record.displayClock(record.end)) · \(record.source.label)")
                    .font(.system(size: 10)).foregroundStyle(SleepPalette.muted)
            }
            Spacer(minLength: 4)
            Text(record.hasSleepDuration ? SleepRecord.durationText(record.asleepMinutes) : record.onlyInBed ? "仅有卧床记录" : record.metadata?.bioNight != nil ? "夜间观测" : "待估算").font(.system(size: 13, weight: .semibold, design: .rounded))
        }.foregroundStyle(SleepPalette.ink).padding(.vertical, 5).contentShape(Rectangle())
    }
}

struct TrendsView: View {
    @EnvironmentObject private var scanner: RingScanner
    @Query(sort: \SleepRecord.end) private var storedRecords: [SleepRecord]
    private var records: [SleepRecord] { storedRecords.filter(\.isVisible) }
    @State private var days = 7
    @State private var stepsMode = false
    @State private var metric = TrendMetric.duration
    @State private var detail: SleepRecord?
    @State private var sourceFilter: String?
    @AppStorage("sleepGoalHours") private var goal = 8.0

    private var periodRecords: [SleepRecord] {
        let start = Calendar.current.date(byAdding: .day, value: 1 - days, to: Calendar.current.startOfDay(for: .now))!
        if sourceFilter == nil, scanner.dashboardDeviceKey != nil {
            return SleepDashboardSource.device.records(records, connectedKB09: scanner.kb09Key, connectedHKBand: scanner.hkBandKey)
                .filter { $0.day >= start && $0.end <= .now }
        }
        let source = sourceFilter ?? records.last(where: { $0.source != .sample })?.seriesKey ?? SleepDataSource.sample.rawValue
        return records.filter { $0.day >= start && $0.end <= .now && $0.seriesKey == source }
    }
    private var durations: [Int] { SleepTrendDay.summarize(periodRecords).map(\.asleepMinutes) }
    private var average: Int { durations.isEmpty ? 0 : durations.reduce(0, +) / durations.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(stepsMode ? "活动趋势" : "睡眠趋势").font(.system(size: 27, weight: .bold)).foregroundStyle(SleepPalette.ink)
                        Text(stepsMode ? "让每一天的活动都看得见" : "比起某一晚，更在意每一天的节奏").font(.system(size: 12)).foregroundStyle(SleepPalette.muted)
                    }
                    Picker("统计内容", selection: $stepsMode) { Text("睡眠").tag(false); Text("步数").tag(true) }
                        .pickerStyle(.segmented).accessibilityIdentifier("trendCategory")
                    Picker("时间范围", selection: $days) { Text("近 7 天").tag(7); Text("近 30 天").tag(30) }.pickerStyle(.segmented)
                        .accessibilityIdentifier("trendPeriod")
                    if stepsMode {
                        AccountStepsSection(days: days, initialSource: scanner.dashboardDeviceKey == nil ? nil : .device, initialDevice: scanner.dashboardDeviceKey)
                    } else {
                        sleepTrends
                    }
                    GroveHealthSummary()
                }.padding(22).frame(maxWidth: 680).frame(maxWidth: .infinity)
            }.background { CanopyBackdrop() }.toolbar(.hidden, for: .navigationBar)
                .sheet(item: $detail) { record in RecordDetailView(record: record) }
        }
    }

    @ViewBuilder private var sleepTrends: some View {
        Picker("数据来源", selection: $sourceFilter) {
            Text(scanner.dashboardDeviceKey == nil ? "自动选择来源" : "当前设备 · " + (scanner.hkBandKey == nil ? scanner.kbModel : scanner.hkModel)).tag(nil as String?)
            ForEach(Array(Set(records.map(\.seriesKey))).sorted(), id: \.self) { key in
                Text(records.first { $0.seriesKey == key }?.seriesLabel ?? key).tag(Optional(key))
            }
        }.font(.system(size: 12))
        Text("不同来源分别统计，示例不会与真实记录混合。手机时长为信号估算，未能估算的记录不计入平均。")
            .font(.system(size: 11)).foregroundStyle(SleepPalette.muted)
        if periodRecords.isEmpty {
            SleepTrendChart(records: [], metric: metric, goal: goal, dayCount: days)
        } else {
            VStack(alignment: .leading, spacing: 15) {
                if let record = periodRecords.last { SourceTag(source: record.source) }
                Picker("统计指标", selection: $metric) { ForEach(TrendMetric.allCases) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).accessibilityIdentifier("trendMetric")
                if durations.isEmpty {
                    Text("这段时间仅有卧床记录，尚无可统计的真实睡眠时长。").font(.subheadline).foregroundStyle(SleepPalette.muted)
                } else { SleepTrendChart(records: periodRecords, metric: metric, goal: goal, dayCount: days) }
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("日均睡眠时长").font(.subheadline).foregroundStyle(SleepPalette.muted)
                        Text(durations.isEmpty ? "--" : SleepRecord.durationText(average)).font(.system(size: 29, weight: .semibold, design: .rounded)).foregroundStyle(SleepPalette.ink)
                    }
                    Spacer()
                    Text("\(periodRecords.count) 条记录").font(.system(size: 11)).foregroundStyle(SleepPalette.muted)
                }
                Text("按睡眠结束日汇总；同一天的夜间睡眠与午睡合并计算时长。没有睡眠记录的日期不计入日均。")
                    .font(.caption).foregroundStyle(SleepPalette.muted)
                Label(metric == .duration ? "虚线为你的睡眠目标" : "缺少睡眠阶段的记录不参与此项统计", systemImage: "info.circle")
                    .font(.system(size: 11)).foregroundStyle(SleepPalette.muted)
            }
            Divider()
            HStack(spacing: 12) {
                trendStat("最长一天", value: durations.max().map(SleepRecord.durationText) ?? "--")
                Spacer()
                trendStat("达成目标", value: durations.isEmpty ? "--" : "\(durations.filter { Double($0) >= goal * 60 }.count) 天")
            }
            SleepRegularityChart(records: periodRecords)
            SectionHeading(title: "每日记录", subtitle: "点开一晚，查看完整数据")
            LazyVStack(spacing: 0) {
                ForEach(periodRecords.reversed()) { record in
                    Button { detail = record } label: { RecordRow(record: record) }.buttonStyle(GrovePressStyle())
                    Divider().padding(.vertical, 8)
                }
            }
        }
    }

    private func trendStat(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 11)).foregroundStyle(SleepPalette.muted)
            Text(value).font(.system(size: 18, weight: .semibold, design: .rounded)).foregroundStyle(SleepPalette.ink)
        }
    }
}

struct RecordDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let record: SleepRecord
    @State private var confirmDelete = false
    @State private var error: String?
    @State private var help: MetricHelp?
    var body: some View {
        NavigationStack {
            List {
                Section { RecordRow(record: record) }
                if !record.isVisible { Section { Text("此系统记录已归档，不参与睡眠统计；独立备注仍保留。") } }
                if record.source == .healthKit { Section("系统记录来源") { SystemSleepSourceView(record: record) } }
                if let phone = record.metadata?.phone { Section { PhoneReportView(night: phone) } }
                if let night = record.metadata?.bioNight { Section { BIONightView(record: record, night: night) } }
                if !record.segments.isEmpty {
                    Section("睡眠阶段") {
                        if record.source != .healthKit || record.hasStages {
                            StageTimeline(record: record).padding(.vertical, 16)
                        } else {
                            Text(record.onlyInBed ? "仅有卧床记录" : "未分期睡眠 · 不推算深睡、浅睡或 REM")
                        }
                        ForEach(SleepStage.allCases.filter { stage in record.segments.contains { $0.stage == stage } }) { stage in
                            Button { help = SleepMetricGuide.stage(stage, record: record) } label: {
                                HStack {
                                    Text(stage.label)
                                    Spacer()
                                    Text(SleepRecord.durationText(record.minutes(stage)))
                                    if let share = record.share(stage) { Text("\(share)%") }
                                    Image(systemName: "info.circle")
                                }
                            }.buttonStyle(GrovePressStyle())
                        }
                    }
                }
                Section("指标与计算依据") {
                    Button { help = SleepMetricGuide.efficiency(record) } label: {
                        LabeledContent("睡眠效率 · 查看说明", value: record.efficiency.map { "\($0)%" } ?? "--")
                    }
                    if let rating = SleepNightRating(record: record) { Button { help = rating.help } label: {
                        LabeledContent("一晚参考分 · 查看算法", value: String(rating.value))
                    } }
                }
                Section("健康体征") {
                    LabeledContent("平均心率", value: record.averageHeartRate.map { String(format: "%.0f 次/分", $0) } ?? "暂无数据")
                    LabeledContent("平均血氧", value: record.averageSpO2.map { String(format: "%.1f%%", $0) } ?? "暂无数据")
                }
                if !record.note.isEmpty { Section("睡前笔记") { Text(record.note) } }
                Section { Button("删除这条记录", role: .destructive) { confirmDelete = true } }
            }
            .navigationTitle("睡眠详情").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $help) { MetricHelpSheet(help: $0) }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .confirmationDialog("删除后可通过之前的备份恢复", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("删除记录", role: .destructive) {
                    context.delete(record)
                    do { try context.save(); dismiss() } catch { context.rollback(); self.error = error.localizedDescription }
                }
            }
            .alert("无法删除", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("知道了", role: .cancel) { error = nil }
            } message: { Text(error ?? "") }
        }
    }
}
