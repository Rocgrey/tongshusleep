import SwiftUI

struct BIAView: View {
    let client: WearableProbeClient
    @EnvironmentObject private var store: BIAStore
    @EnvironmentObject private var health: HealthOverviewStore
    @AppStorage("biaReferenceSex") private var referenceSexChoice = "auto"
    @State private var selectedID: String?
    @State private var info: BIAMetric?
    @State private var showsGuide = false
    @State private var confirmsDelete = false
    @State private var showsAbout = false
    @State private var showsAllMetrics = false
    @State private var showsOtherMetrics = false
    @State private var showsEarlierReports = false
    @State private var showsProfile = false
    @State private var referenceOverride: HealthReferenceSex?
    private let featuredMetrics: [BIAMetric] = [.bodyFatPercentage, .muscleMassKg, .bodyWaterPercentage, .visceralFatLevel]
    private var otherMetrics: [BIAMetric] { BIAMetric.allCases.filter { !featuredMetrics.contains($0) } }
    private var selected: BIAReport? { store.reports.first { $0.id == selectedID } ?? store.reports.first }
    private var referenceSex: HealthReferenceSex {
        if let referenceOverride { return referenceOverride }
        if let profile = selected?.readingProfile ?? store.profile { return profile.sex }
        if referenceSexChoice == "female" { return .female }
        if referenceSexChoice == "male" { return .male }
        return health.snapshot?.referenceSex ?? .unspecified
    }
    private var referenceAge: Int? { (selected?.readingProfile ?? store.profile)?.age }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                profileStrip
                if selected == nil || showsGuide {
                    guide
                } else if let report = selected {
                    reportPicker
                    overview(report)
                    historyReports
                    referenceGroupPicker
                }
                BIAMeasurementPanel(client: client, hasReport: selected != nil, showsGuide: $showsGuide)
                if let error = store.error { Label(error, systemImage: "exclamationmark.circle").font(.callout) }
                if let report = selected {
                    HStack {
                        Text("体成分报告").font(.title2.bold())
                        Spacer()
                        Text("\(report.availableCount)/22 项").font(.caption).foregroundStyle(SleepPalette.muted)
                    }
                    Picker("体成分显示范围", selection: $showsAllMetrics) {
                        Text("重点").tag(false)
                        Text("全部 22 项").tag(true)
                    }.pickerStyle(.segmented).accessibilityIdentifier("biaMetricScope")
                    LazyVStack(alignment: .leading, spacing: 28) {
                        ForEach(showsAllMetrics ? BIAMetric.allCases : featuredMetrics) { metric in
                            BIAMetricRow(metric: metric, report: report, referenceSex: referenceSex,
                                referenceAge: referenceAge, featured: !showsAllMetrics, showInfo: { info = metric })
                        }
                        if !showsAllMetrics {
                            DisclosureGroup("全部体成分指标 · 18 项", isExpanded: $showsOtherMetrics) {
                                LazyVStack(spacing: 16) {
                                    ForEach(otherMetrics) { metric in
                                        BIAMetricRow(metric: metric, report: report, referenceSex: referenceSex, referenceAge: referenceAge, showInfo: { info = metric })
                                    }
                                }.padding(.top, 16)
                            }.font(.subheadline.weight(.semibold)).accessibilityIdentifier("biaOtherMetrics")
                        }
                    }
                    provenance(report)
                }
            }.padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .background { CanopyBackdrop() }.foregroundStyle(SleepPalette.ink)
        .navigationTitle("生物阻抗与体成分").navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .safeAreaInset(edge: .bottom, spacing: 0) { BIAMeasurementDock(client: client) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showsAbout = true } label: { Image(systemName: "info.circle").frame(width: 44, height: 44) }
                    .accessibilityLabel("体成分测量说明")
            }
        }
        .sheet(item: $info) { metric in
            BIAInfoSheet(title: metric.title, paragraphs: [metric.explanation,
                metric.rangeExplanation,
                BIAReferenceCatalog.attribution, BIAReferenceCatalog.limitations,
                BIAReferenceCatalog.entry(metric)?.sourceNote ?? "分档参考随附参数表，不是疾病诊断。",
                "结论：" + metric.conclusion(for: selected?[metric], sex: referenceSex, age: referenceAge),
                "建议：" + metric.advice(for: selected?[metric], sex: referenceSex, age: referenceAge),
                BIAReferenceCatalog.entry(metric).flatMap { $0.generalAdvice.isEmpty ? nil : "参数表一般说明：" + $0.generalAdvice } ?? "以设备说明和专业意见为准。"])
        }
        .sheet(isPresented: $showsProfile) {
            NavigationStack {
                BIAProfileForm { showsProfile = false }.navigationTitle("测量资料").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { showsProfile = false } } }
            }
        }
        .sheet(isPresented: $showsAbout) {
            BIAInfoSheet(title: "了解这份报告", paragraphs: [
                "这份报告来自 BIO 返回的 BIAOutput 体成分结果，不使用 App 自编公式补算。这里只作个人记录和科普参考，不作诊断。",
                "佩戴手环，手指轻触左右两侧电极，保持安静，双手不要相碰。以设备说明和适用条件为准。",
                "测量约 35 秒后读取设备历史。实时结果标记不代表完整报告，旧历史也可能被读到。",
                "新版协议包含测量时间；仅在设备时间和时区可校验时展示，旧版未提供则留空。协议未确认设备使用的身高体重、算法版本和参考人群。首次读取附上当前账号资料快照，不代表设备实际使用了这些输入。旧报告不追补资料。",
                "范围、名词解释、结果和建议取自随附 BIA 参数表原文。" + BIAReferenceCatalog.attribution + "。" + BIAReferenceCatalog.limitations,
                "参考分组优先沿用报告首次读取时的资料，也可单独切换，仅影响科普对照，不改动设备数值。未满18岁不套用成人档位。肌肉量、去脂体重表中单位为百分比，但协议返回 kg，因此不套用该范围。",
                "BMI 本地对照只由填写的身高体重计算，不覆盖设备 BMI，不据此计算体脂率。测量资料仅保存于当前账号的本机空间，尚无云端资料同步接口。",
                "新报告默认只保存在当前账号的本机空间；现有设备接入诊断报告仍遵循原有自动同步设置。不同设备、算法和测量条件的结果不宜直接比较。"
            ])
        }
        .confirmationDialog("删除这份本机报告？", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("删除报告", role: .destructive) {
                if let report = selected { Task { await store.delete(report.id); selectedID = nil } }
            }
        } message: { Text("不会删除手环内的记录；以后重新读取设备时可能再次导入。") }
        .onDisappear { client.cancelBIA() }
        .onChange(of: store.scope) { _, _ in
            selectedID = nil; showsAllMetrics = false; showsOtherMetrics = false; showsEarlierReports = false
            referenceOverride = nil; showsProfile = false
            client.cancelBIA()
        }
        #if DEBUG
        .task {
            if ProcessInfo.processInfo.arguments.contains("-ui-testing-bia-report"),
               let scope = store.scope, store.reports.isEmpty {
                await store.merge(BIAFixtures.reports(), scope: scope)
            }
        }
        #endif
    }

    private var guide: some View { BIAMeasurementGuide() }

    private var reportPicker: some View {
        HStack {
            Menu {
                ForEach(store.reports) { report in
                    Button { select(report) } label: {
                        Text("读取于 \(report.readAt.formatted(.dateTime.year().month().day().hour().minute())) · 序号 \(report.sequence)")
                    }
                }
            } label: {
                Label(selected.map { "读取于 " + $0.readAt.formatted(.dateTime.month().day().hour().minute()) } ?? "历史报告", systemImage: "clock.arrow.circlepath")
                    .font(.subheadline.weight(.medium))
            }.accessibilityIdentifier("biaHistoryPicker")
                .accessibilityValue(selected.map { "序号 \($0.sequence)" } ?? "无报告")
            Spacer(minLength: 4)
            Button { confirmsDelete = true } label: { Image(systemName: "trash").frame(width: 44, height: 44) }
                .accessibilityLabel("删除这份体成分报告")
        }
    }

    private func select(_ report: BIAReport) { selectedID = report.id; showsGuide = false; referenceOverride = nil }

    private var profileStrip: some View {
        Button { showsProfile = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.rectangle").foregroundStyle(CanopyTheme.color { $0.chart(1) })
                VStack(alignment: .leading, spacing: 5) {
                    Text("本次测量资料").font(.caption.weight(.semibold))
                    Text(store.profile?.summary ?? "填写身高、体重、性别与年龄").font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                    if let profile = store.profile {
                        Text("本地 BMI \(profile.bmi.formatted(.number.precision(.fractionLength(1)))) · 报告以设备值为准")
                            .font(.caption).foregroundStyle(SleepPalette.muted)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "pencil")
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background { CanopyCardSurface() }
        }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("biaEditProfile")
    }

    private var referenceGroupPicker: some View {
        Menu {
            Button { referenceOverride = nil } label: {
                if referenceOverride == nil { Label("使用报告或测量资料", systemImage: "checkmark") }
                else { Text("使用报告或测量资料") }
            }
            Button { referenceOverride = .male } label: {
                if referenceSex == .male { Label("男性参考组", systemImage: "checkmark") }
                else { Text("男性参考组") }
            }.accessibilityIdentifier("biaReferenceMale")
            Button { referenceOverride = .female } label: {
                if referenceSex == .female { Label("女性参考组", systemImage: "checkmark") }
                else { Text("女性参考组") }
            }.accessibilityIdentifier("biaReferenceFemale")
        } label: {
            Label(referenceSex == .female ? "女性参考组" : referenceSex == .male ? "男性参考组" : "选择参考组", systemImage: "person.crop.circle")
                .font(.caption.weight(.medium)).frame(minHeight: 44)
        }.accessibilityIdentifier("biaReferenceGroup")
    }

    private var historyReports: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("历史报告").font(.headline)
                Spacer()
                Text("\(store.reports.count) 份").font(.caption).foregroundStyle(SleepPalette.muted)
            }
            ForEach(Array(store.reports.prefix(3))) { report in historyRow(report) }
            if store.reports.count > 3 {
                DisclosureGroup("更早的报告 · \(store.reports.count - 3) 份", isExpanded: $showsEarlierReports) {
                    LazyVStack(spacing: 12) {
                        ForEach(Array(store.reports.dropFirst(3))) { report in historyRow(report) }
                    }.padding(.top, 12)
                }.font(.subheadline).accessibilityIdentifier("biaEarlierReports")
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("biaHistoryList")
    }

    private func historyRow(_ report: BIAReport) -> some View {
        Button { select(report) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("读取于 " + report.readAt.formatted(.dateTime.year().month().day().hour().minute().second()))
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                    Text(report.deviceName).font(.caption).foregroundStyle(SleepPalette.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: selected?.id == report.id ? "checkmark.circle.fill" : "chevron.right")
                    .foregroundStyle(SleepPalette.teal).frame(width: 24)
            }.foregroundStyle(SleepPalette.ink).padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background { CanopyCardSurface() }
        }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("biaHistory-\(report.sequence)")
            .accessibilityValue(selected?.id == report.id ? "当前报告" : "查看报告")
    }

    private func overview(_ report: BIAReport) -> some View {
        VStack(spacing: 20) {
            if report.deviceName.contains("界面测试") {
                Label("界面测试示例 · 非真实测量", systemImage: "testtube.2").font(.caption).foregroundStyle(SleepPalette.ink)
            }
            HStack(alignment: .center, spacing: 12) {
                percentage(report[.bodyFatPercentage], title: "体脂肪率", tint: SleepPalette.rose)
                Image(systemName: "figure.stand").resizable().scaledToFit().foregroundStyle(SleepPalette.rem.gradient)
                    .frame(width: 38, height: 150).accessibilityHidden(true)
                percentage(report[.bodyWaterPercentage], title: "身体水分率", tint: SleepPalette.teal)
            }
            HStack(spacing: 6) {
                Image(systemName: "waveform.path.ecg").foregroundStyle(SleepPalette.rem)
                Text("设备估计 · \(report.availableCount) 项已返回").font(.caption)
            }
            Text("图环仅表示返回的百分比，不代表健康评分。")
                .font(.caption2).foregroundStyle(SleepPalette.muted)
            if let profile = report.readingProfile {
                Text("首次读取资料 · " + profile.summary).font(.caption).foregroundStyle(SleepPalette.muted)
                    .accessibilityIdentifier("biaReportProfileSnapshot")
            }
        }.frame(maxWidth: .infinity).padding(.vertical, 20).accessibilityIdentifier("biaReportOverview")
    }
    private func percentage(_ value: Double?, title: String, tint: Color) -> some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().stroke(SleepPalette.line, lineWidth: 10)
                if let value {
                    Circle().trim(from: 0, to: value / 100).stroke(tint.gradient, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Text(value.map { $0.formatted(.number.precision(.fractionLength(1))) + "%" } ?? "—")
                    .font(.system(.title2, design: .rounded).weight(.semibold)).minimumScaleFactor(0.7).padding(8)
            }.frame(maxWidth: 210).aspectRatio(1, contentMode: .fit)
            Text(title).font(.caption).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
    private func provenance(_ report: BIAReport) -> some View {
        DisclosureGroup("来源与读取说明") {
            VStack(alignment: .leading, spacing: 8) {
                Text(report.deviceName)
                Text("固件：\(report.firmware ?? "未提供") · 历史类型 15 · 序号 \(report.sequence)")
                Text("首次读取：\(report.readAt.formatted())")
                Text("最近读取：\(report.lastReadAt.formatted())")
                Text(report.measuredAt.map { "测量时间：" + $0.formatted() } ?? "测量时间：设备未提供可校验时间。")
                Text(report.readingProfile.map { "首次读取资料：" + $0.summary } ?? "首次读取资料：未记录，不追补历史资料。")
                if let profile = report.readingProfile {
                    Text("资料录入于：" + profile.recordedAt.formatted() + "；非设备确认的测量输入。")
                }
                Text("报告中的项目可能相互重叠，不可相加；没有返回的项目保持空白。")
            }.font(.caption).foregroundStyle(SleepPalette.muted).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
        }.font(.subheadline)
    }
}

/// Sensor bursts only invalidate this small panel, not the history and 22 charts.
private struct BIAMeasurementPanel: View {
    @ObservedObject var client: WearableProbeClient
    @EnvironmentObject private var store: BIAStore
    var hasReport: Bool
    @Binding var showsGuide: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if client.biaState.isActive {
                HStack(spacing: 18) {
                    ZStack {
                        Circle().stroke(SleepPalette.line, lineWidth: 6)
                        if client.biaState == .measuring {
                            Circle().trim(from: 0, to: Double(35 - client.biaSecondsRemaining) / 35)
                                .stroke(SleepPalette.teal, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                            Text("\(client.biaSecondsRemaining)s").font(.title3.monospacedDigit())
                        } else { ProgressView() }
                    }.frame(width: 76, height: 76).accessibilityLabel("采集剩余时间，不代表报告完成度")
                    VStack(alignment: .leading, spacing: 5) {
                        Text(client.biaState == .reading ? "读取报告" : "采集信号").font(.headline)
                        Text("\(client.biaAcquisition.packets) 个信号包").font(.caption).foregroundStyle(SleepPalette.muted)
                        if let contact = client.biaAcquisition.contact {
                            Label(contact ? "已接触电极" : "请调整电极接触", systemImage: contact ? "checkmark.circle" : "hand.point.up.left")
                                .font(.caption).foregroundStyle(SleepPalette.teal)
                        }
                    }
                    Spacer(minLength: 0)
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack { historyButton; Spacer(minLength: 8); guideButton }
                    VStack(alignment: .leading, spacing: 8) { historyButton; guideButton }
                }.font(.subheadline)
            }
            Text(client.biaStatus).font(.caption).foregroundStyle(SleepPalette.muted)
                .accessibilityIdentifier("biaStatus")
            if !client.canMeasureBIA && !client.biaState.isActive {
                Label(client.isBusy ? "请等待设备同步结束" : "请在监测与设备中连接 BIO 后测量", systemImage: "link")
                    .font(.caption).foregroundStyle(SleepPalette.muted)
            }
        }.padding(.vertical, 8)
    }
    private var historyButton: some View {
        Button { client.startBIA(historyOnly: true) } label: { Label("读取已有报告", systemImage: "arrow.clockwise") }
            .disabled(!client.canMeasureBIA || store.scope == nil)
    }
    @ViewBuilder private var guideButton: some View {
        if hasReport {
            Button { showsGuide.toggle() } label: { Image(systemName: "hand.point.up.left").frame(width: 44, height: 44) }
                .accessibilityLabel("查看测量姿势")
        }
    }
}

private struct BIAMetricRow: View {
    var metric: BIAMetric
    var report: BIAReport
    var referenceSex: HealthReferenceSex = .unspecified
    var referenceAge: Int?
    var featured = false
    var showInfo: () -> Void
    @ScaledMetric(relativeTo: .title) private var headingSize = 28.0
    @ScaledMetric(relativeTo: .largeTitle) private var valueSize = 40.0
    @ScaledMetric(relativeTo: .subheadline) private var compactHeadingSize = 14.0
    @ScaledMetric(relativeTo: .title2) private var compactValueSize = 24.0
    private var tint: Color {
        switch BIAMetric.allCases.firstIndex(of: metric)! % 4 {
        case 0: SleepPalette.rose
        case 1: SleepPalette.teal
        case 2: SleepPalette.rem
        default: SleepPalette.awake
        }
    }
    private var reference: BIAReference? { BIAReference.reference(for: metric, sex: referenceSex, age: referenceAge) }
    private var resultTint: Color {
        guard let value = report[metric], let reference, let index = reference.index(for: value) else { return tint }
        return BIARangeColor.color(reference.labels[index])
    }
    var body: some View {
        VStack(alignment: .leading, spacing: featured ? 16 : 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: metric.symbol).font(.title3).foregroundStyle(tint).frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 4) {
                    Text(metric.title).font(.system(size: featured ? headingSize : compactHeadingSize, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("biaTitle-" + metric.rawValue)
                    Text(report[metric] == nil ? "设备未返回" : "已记录 · 设备估计").font(.caption2).foregroundStyle(SleepPalette.muted)
                }
                Spacer(minLength: 4)
                Button(action: showInfo) { Image(systemName: "info.circle").frame(width: 44, height: 44) }
                    .accessibilityLabel(metric.title + "结论与建议")
                    .accessibilityIdentifier("biaMetricHelp-" + metric.rawValue)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(report[metric].map { BIAReference.roundedForDisplay($0).formatted(.number.precision(.fractionLength(0...2))) } ?? "—")
                    .font(.system(size: featured ? valueSize : compactValueSize, weight: .semibold, design: .rounded)).monospacedDigit()
                    .accessibilityIdentifier("biaValue-" + metric.rawValue)
                Text(metric.unit).font(.caption).foregroundStyle(SleepPalette.muted)
            }
            if featured {
                Text(metric.explanation).font(.caption).foregroundStyle(SleepPalette.muted).lineLimit(2)
            }
            if report[metric] != nil {
                if let reference, let value = report[metric] {
                    BIAReferenceBar(reference: reference, value: value, metric: metric)
                } else {
                    Text("暂无可比范围 · 保留设备数值").font(.caption).foregroundStyle(SleepPalette.muted)
                }
            }
            if report[metric] != nil && reference != nil {
                BIAResultBlock(title: report[metric].flatMap { reference?.status(for: $0) } ?? "状态", text: metric.conclusion(for: report[metric], sex: referenceSex, age: referenceAge), tint: resultTint,
                    identifier: "biaConclusion-" + metric.rawValue, showInfo: showInfo, embedded: !featured)
                BIAResultBlock(title: "建议", text: metric.advice(for: report[metric], sex: referenceSex, age: referenceAge), tint: resultTint,
                    identifier: "biaAdvice-" + metric.rawValue, showInfo: showInfo, embedded: !featured)
            }
            if report[metric] == nil {
                RoundedRectangle(cornerRadius: 4).fill(tint.opacity(0.1)).frame(height: 16)
                    .overlay { Text("暂无结果").font(.caption2).foregroundStyle(SleepPalette.muted) }.accessibilityHidden(true)
            }
            if !featured {
                Button(action: showInfo) { Label("结论与建议", systemImage: "text.bubble").font(.caption).frame(minHeight: 44) }
            }
        }.padding(featured ? 0 : 16)
            .background { if !featured { CanopyCardSurface(tint: tint) } }
            .padding(.vertical, featured ? 12 : 0)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("biaMetric-" + metric.rawValue)
    }
}

/// Category bars are separate from the measured-history chart; color never implies a score.
private struct BIAReferenceBar: View {
    let reference: BIAReference
    let value: Double
    let metric: BIAMetric
    @ScaledMetric(relativeTo: .caption2) private var thresholdHeight = 24.0
    private func color(_ index: Int) -> Color {
        BIARangeColor.color(reference.labels[index])
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { proxy in
                let fraction = reference.markerFraction(for: value) ?? 0
                ZStack(alignment: .topLeading) {
                    ForEach(reference.boundaries.indices, id: \.self) { index in
                        Text(reference.boundaries[index].formatted(.number.precision(.fractionLength(1))))
                            .font(.caption2.monospacedDigit()).foregroundStyle(SleepPalette.muted)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .frame(width: max(1, proxy.size.width / CGFloat(reference.labels.count) - 4))
                            .position(x: proxy.size.width * CGFloat(index + 1) / CGFloat(reference.labels.count), y: thresholdHeight / 2)
                    }
                    HStack(spacing: 0) {
                        ForEach(reference.labels.indices, id: \.self) { index in
                            Rectangle().fill(color(index).gradient)
                                .frame(maxWidth: .infinity)
                        }
                    }.frame(height: 12).clipShape(Capsule()).offset(y: thresholdHeight + 6)
                    // System semantic blue and white identify position, independent of range colors.
                    Circle().fill(Color(uiColor: .systemBlue)).overlay { Circle().strokeBorder(.white, lineWidth: 2) }
                        .frame(width: 16, height: 16)
                        .position(x: min(max(8, proxy.size.width * fraction), max(8, proxy.size.width - 8)), y: thresholdHeight + 12)
                }
            }.frame(height: thresholdHeight + 20).accessibilityHidden(true)
            HStack(alignment: .top, spacing: 3) {
                ForEach(reference.labels.indices, id: \.self) { index in
                    Text(reference.labels[index]).font(.caption2.weight(.medium))
                        .frame(maxWidth: .infinity).multilineTextAlignment(.center)
                }
            }.fixedSize(horizontal: false, vertical: true)
            Text(BIAReferenceCatalog.attribution).font(.caption2).foregroundStyle(SleepPalette.muted)
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel(metric.title + "，" + (reference.status(for: value) ?? "无结果") + "，科普参考。分界值 " + reference.boundaries.map { $0.formatted() }.joined(separator: "、"))
            .accessibilityIdentifier("biaRange-" + metric.rawValue)
    }
}

private struct BIAInfoSheet: View {
    var title: String
    var paragraphs: [String]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(paragraphs, id: \.self) { Text($0).frame(maxWidth: .infinity, alignment: .leading) }
                }.padding(22).frame(maxWidth: 680).frame(maxWidth: .infinity)
            }.background { CanopyBackdrop() }.foregroundStyle(SleepPalette.ink)
                .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}

#if DEBUG
/// Only reachable via an explicit UI-test launch flag; never connected to BLE or upload.
enum BIAFixtures {
    static func reports() -> [BIAReport] {
        (0..<4).compactMap { index in
            var output = IW_BIAOutput()
            output.bodyFatPercentage = 22 + Float(index) * 0.2; output.bodyWaterPercentage = 57 + Float(index) * 0.1
            output.muscleMassKg = 42; output.bodyFatKg = 14; output.bodyWaterKg = 36
            output.visceralFatLevel = 5; output.boneMassKg = 2.5; output.proteinKg = 10
            output.bmrKcal = 1450; output.phaseAngleDeg = 5.6; output.impedanceOhm = 530
            output.icwKg = 23; output.ecwKg = 13; output.fatFreeMassKg = 49
            output.bodyCellMassKg = 30; output.intracellularMassKg = 29; output.extracellularMassKg = 20
            output.naKRatio = 1; output.bmi = 21; output.bodyCellMassIndex = 10; output.proteinFactor = 1
            // Deliberately absent idealWeightKg exercises missing-value UI without a target.
            var wire = IW_HisData(); wire.seq = UInt32(index); wire.thirdPartyDataV2.biaoutputData = output
            let date = Date(timeIntervalSince1970: 1_795_939_200 + Double(index) * 86400)
            guard let record = try? WearableProbeProtocol.record(wire, type: 15, receivedAt: date) else { return nil }
            return try? BIAReport.decode(record, deviceKey: "ui-bia-only", name: "BIO · 界面测试示例", firmware: "synthetic")
        }
    }
}
#endif
