import SwiftUI
import SwiftData
import Charts

// Navigation shares the existing stores and model container; no second data stack.
enum GroveModule: String, Identifiable {
    case monitoring, trends, health
    var id: String { rawValue }
}

struct GroveModuleSheet<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("晚上好").font(.caption.weight(.semibold)).foregroundStyle(SleepPalette.muted)
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).frame(width: 44, height: 44) }
                    .accessibilityLabel("返回主页").accessibilityIdentifier("closeGroveModule")
            }.padding(.horizontal, 20)
            content()
        }.background { CanopyBackdrop() }.presentationDragIndicator(.visible)
            .accessibilityElement(children: .contain).accessibilityIdentifier("groveModuleSurface")
    }
}

struct GroveModuleContent: View {
    let module: GroveModule
    var body: some View {
        GroveModuleSheet {
            switch module {
            case .monitoring: NavigationStack { MonitoringView() }
            case .trends: TrendsView()
            case .health: NavigationStack { HealthOverviewView() }
            }
        }
    }
}

struct GrovePageHeading: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: SleepPalette.Layout.compact) {
            Text("晚上好").font(.caption.weight(.semibold)).foregroundStyle(SleepPalette.teal)
            Text(title).font(.largeTitle.bold()).foregroundStyle(SleepPalette.ink)
            Text(subtitle).font(.subheadline).foregroundStyle(SleepPalette.muted)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GroveFeatureRow: View {
    let title: String
    let subtitle: String
    let icon: String
    var tint = SleepPalette.teal
    var body: some View {
        HStack(spacing: SleepPalette.Layout.inset) {
            Image(systemName: icon).font(.title2).foregroundStyle(tint)
                .frame(width: 52, height: 56).background(tint.opacity(0.06), in: RoundedRectangle(cornerRadius: SleepPalette.Layout.radius))
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline).foregroundStyle(SleepPalette.ink)
                Text(subtitle).font(.caption).foregroundStyle(SleepPalette.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(SleepPalette.muted)
        }.padding(.vertical, 10).contentShape(Rectangle())
    }
}

struct GroveSleepShortcuts: View {
    @Binding var module: GroveModule?
    @EnvironmentObject private var routes: AppRoutes
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 220 : 120))], spacing: 18) {
            shortcut("设备监测", kind: 0, destination: .monitoring)
            shortcut("睡眠趋势", kind: 1, destination: .trends)
            shortcut("系统健康", kind: 2, destination: .health)
            Button { routes.receive("classroom") } label: { tile("睡眠学堂", kind: 3) }
                .buttonStyle(GrovePressStyle()).accessibilityIdentifier("grove-classroom")
        }
    }
    private func shortcut(_ title: String, kind: Int, destination: GroveModule) -> some View {
        Button { module = destination } label: { tile(title, kind: kind) }
            .buttonStyle(GrovePressStyle()).accessibilityIdentifier("grove-" + destination.rawValue)
    }
    private func tile(_ title: String, kind: Int) -> some View {
        VStack(spacing: 8) {
            CanopyBlockIcon(kind: kind).frame(width: 64, height: 64)
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(SleepPalette.ink)
        }.frame(maxWidth: .infinity, minHeight: 108)
    }
}

struct GroveRelaxView: View {
    var isSelected = true
    @EnvironmentObject private var content: ContentStore
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var routes: AppRoutes
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var route: String?
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    Text("助眠工具").font(.largeTitle.weight(.semibold)).foregroundStyle(SleepPalette.ink)
                    NavigationLink { BreathingView() } label: {
                        HStack(spacing: 18) {
                            CanopyBlockIcon(kind: 3).frame(width: 76, height: 76)
                            VStack(alignment: .leading, spacing: 6) {
                                Text("4-7-8 呼吸").font(.title3.weight(.semibold))
                                Text("跟着声音，慢下来").font(.caption).foregroundStyle(SleepPalette.muted)
                            }
                            Spacer(minLength: 0); Image(systemName: "play.circle.fill").font(.title2)
                        }.foregroundStyle(SleepPalette.ink).padding(18).background { CanopyCardSurface() }
                    }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("groveBreathing")
                    NavigationLink { GroveProductsView(isSelected: isSelected) } label: {
                        AnyLayout(typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(spacing: 16))) {
                            ContentCover(name: "palm-device-official", ratio: 1.5).frame(width: 112).clipShape(RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 6) {
                                Text("掌心安睡仪").font(.headline)
                                Text("介绍 · 使用 · 购买").font(.caption).foregroundStyle(SleepPalette.muted)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.right")
                        }.foregroundStyle(SleepPalette.ink).padding(18).background { CanopyCardSurface() }
                    }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("groveProducts")
                    TonightSleepCard(compact: true)
                    NavigationLink { WhiteNoiseView() } label: {
                        HStack(spacing: 18) {
                            NoiseArtwork(sound: GroveNoise.library[0]).frame(width: 76, height: 76).clipShape(RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 6) {
                                Text("音乐与白噪音").font(.title3.weight(.semibold))
                                Text("24 段声音").font(.caption).foregroundStyle(SleepPalette.muted)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.right").font(.title3)
                        }.foregroundStyle(SleepPalette.ink).padding(18).background { CanopyCardSurface() }
                    }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("groveNoise")
                    SleepSoundSuggestions()
                    SleepPlanEntry()
                    ForEach(content.items.filter { ["noise", "breathing", "goodnight", "story"].contains($0.kind) }) { item in
                        NavigationLink { ClassroomDetailView(item: item) } label: { ContentTile(item: item) }.buttonStyle(GrovePressStyle())
                    }
                }.padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
            }.background { CanopyBackdrop() }.toolbar(.hidden, for: .navigationBar)
                .task(id: "\(isSelected)|\(routes.deliveryID)|\(routes.target ?? "")") {
                    guard isSelected else { return }
                    if ["breathing", "noise", "goodnight"].contains(routes.target ?? "") { route = routes.target; routes.target = nil }
                }
                .groveCatalogRefresh(isSelected: isSelected)
                .sheet(isPresented: Binding(get: { route != nil }, set: { if !$0 { route = nil } })) {
                    NavigationStack {
                        Group {
                            if route == "breathing" { BreathingView() }
                            else if route == "noise" { WhiteNoiseView() }
                            else { GoodnightView() }
                        }.toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { route = nil } } }
                    }
                }
        }
    }
}

struct GroveProductsView: View {
    var isSelected = true
    @EnvironmentObject private var content: ContentStore
    var body: some View {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    Text("掌心安睡仪").font(.title.bold()).foregroundStyle(SleepPalette.ink)
                    ContentCover(name: "palm-device-official", ratio: 2.6)
                        .accessibilityLabel("掌心安睡仪官方产品图：蓝色与白色机身")
                    SectionHeading(title: "商品与购买", subtitle: "来自平台的已发布商品")
                    if let message = content.message { Text(message).font(.caption).foregroundStyle(SleepPalette.muted) }
                    if content.isLoading { ProgressView("正在更新商品") }
                    let products = content.items.filter { $0.kind == "product" }
                    if products.isEmpty {
                        ContentUnavailableView("暂无已发布商品", systemImage: "bag", description: Text("商品发布后会在这里展示，可以下拉刷新。"))
                    }
                    ForEach(products) { item in
                        ProductTile(item: item)
                        if !item.body.isEmpty { Text(item.body).font(.body).foregroundStyle(SleepPalette.muted).lineSpacing(6) }
                    }
                    Label("购买将在京东完成", systemImage: "arrow.up.right.square").font(.caption).foregroundStyle(SleepPalette.muted)
                    ProductIntroductionView()
                }.padding(22).frame(maxWidth: 680).frame(maxWidth: .infinity)
            }.background { CanopyBackdrop() }.navigationTitle("掌心安睡仪").navigationBarTitleDisplayMode(.inline)
                .toolbar(.visible, for: .navigationBar)
                .groveCatalogRefresh(isSelected: isSelected)
    }
}

private struct GroveCatalogRefresh: ViewModifier {
    let isSelected: Bool
    @EnvironmentObject private var content: ContentStore
    @EnvironmentObject private var account: AccountStore
    @Environment(\.scenePhase) private var scenePhase
    func body(content view: Content) -> some View {
        view.refreshable { await content.refresh(client: account.client, force: true) }
            .task(id: isSelected && scenePhase == .active) {
                guard isSelected, scenePhase == .active else { return }
                while !Task.isCancelled {
                    await content.refresh(client: account.client)
                    do { try await Task.sleep(for: .seconds(60)) } catch { return }
                }
            }
    }
}
extension View {
    func groveCatalogRefresh(isSelected: Bool) -> some View { modifier(GroveCatalogRefresh(isSelected: isSelected)) }
}

struct GroveCenterView: View {
    @EnvironmentObject private var scanner: RingScanner
    var isSelected = true
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var membership: MembershipStore
    @State private var module: GroveModule?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Button { account.open(.profile) } label: {
                        GroveFeatureRow(title: account.session?.user.username ?? "我的账号", subtitle: "账号资料与健康记录同步", icon: "person.crop.circle.fill").groveWash(.mint)
                    }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("groveAccount")
                    NavigationLink { MonitoringView() } label: {
                        GroveFeatureRow(title: "监测与设备", subtitle: "设备连接、手机监测与本地数据", icon: "sensor.fill").groveWash(.mint)
                    }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("groveMonitoring")
                    NavigationLink { MembershipView() } label: {
                        GroveFeatureRow(title: membership.status?.title ?? "睡眠会员", subtitle: membership.status?.isActive == true ? "网站与 App 会员权益已同步" : "月卡 · 年卡 · 永久会员", icon: "crown.fill", tint: SleepPalette.awake).groveWash(.honey)
                    }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("membershipEntry")
                    NavigationLink { SleepAssetsView() } label: {
                        GroveFeatureRow(title: "睡眠资产", subtitle: "星光 · 里程碑 · 21 天计划", icon: "sparkles", tint: SleepPalette.teal).groveWash(.honey)
                    }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("sleepAssetsEntry")
                    Divider()
                    SectionHeading(title: "记录与设备")
                    Button { module = .health } label: {
                        GroveFeatureRow(title: "身体状态", subtitle: "从系统健康读取真实记录", icon: "heart.text.clipboard", tint: GroveColor.coral.tint).groveWash(.coral)
                    }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("groveHealth")
                    if scanner.isBIO7349Connected {
                        NavigationLink { BIAEntryView(client: scanner.wearable) } label: {
                            GroveFeatureRow(title: "生物阻抗与体成分", subtitle: "BIO-7349 测量 · 本机报告", icon: "waveform.path.ecg", tint: SleepPalette.rem).groveWash(.lavender)
                        }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("biaEntry")
                    }
                    Divider()
                    SectionHeading(title: "为自己设定节奏")
                    NavigationLink { ReminderSettingsView() } label: {
                        GroveFeatureRow(title: "睡眠计划与提醒", subtitle: "每日内容、睡前时间与通知设置", icon: "bell", tint: SleepPalette.awake)
                    }.buttonStyle(GrovePressStyle())
                    NavigationLink { AppSettingsView() } label: {
                        GroveFeatureRow(title: "设置", subtitle: "外观、候选语音与本机存储", icon: "gearshape", tint: SleepPalette.deep)
                    }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("enhancedSettings")
                    Text("晚上好 · \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                        .font(.caption).foregroundStyle(SleepPalette.muted).frame(maxWidth: .infinity).padding(.top, 20)
                }.padding(22).frame(maxWidth: 680).frame(maxWidth: .infinity)
            }.background { CanopyBackdrop() }.toolbar(.hidden, for: .navigationBar)
                .sheet(item: $module) { GroveModuleContent(module: $0) }
        }
    }
}

/// A compact projection of the existing HealthKit store, never a second estimate algorithm.
struct GroveHealthSummary: View {
    @EnvironmentObject private var health: HealthOverviewStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("healthManualProfile") private var manualProfile = false
    @AppStorage("healthReferenceAge") private var ageText = ""
    @State private var showsHealth = false
    private var age: ExploratoryAgeEstimate? {
        let metrics: [HealthMetric] = [.sleep, .steps, .restingHeart, .hrv]
        return FitnessAge.exploratory(Dictionary(uniqueKeysWithValues: metrics.map { ($0, health.days(for: $0)) }),
            actualAge: manualProfile ? Int(ageText) : health.snapshot?.age, now: .now)
    }
    var body: some View {
        let metrics: [HealthMetric] = [.steps, .restingHeart, .hrv]
        let available = metrics.filter { !health.days(for: $0).isEmpty }
        if !available.isEmpty {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    SectionHeading(title: "活动与恢复", subtitle: "来自系统健康 · 各项按自己的记录日期展示")
                    Spacer(minLength: 4)
                    Button { showsHealth = true } label: { Image(systemName: "arrow.up.right").frame(width: 44, height: 44) }
                        .accessibilityLabel("查看完整身体状态")
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 260 : 140), alignment: .leading)], alignment: .leading, spacing: 20) {
                    ForEach(available) { metric in
                        let days = Array(health.days(for: metric).suffix(7))
                        if let latest = days.last {
                            VStack(alignment: .leading, spacing: 6) {
                                Label(metric.title, systemImage: metric.symbol).font(.caption).foregroundStyle(SleepPalette.muted)
                                Text(latest.value.formatted(.number.precision(.fractionLength(0...1))) + " " + metric.unit)
                                    .font(.headline).foregroundStyle(SleepPalette.ink)
                                Text(latest.date.formatted(.dateTime.month().day())).font(.caption2).foregroundStyle(SleepPalette.muted)
                                Chart(days) { day in
                                    LineMark(x: .value("日期", day.date), y: .value(metric.title, day.value))
                                        .foregroundStyle(metric == .steps ? SleepPalette.teal : SleepPalette.rose)
                                    PointMark(x: .value("日期", day.date), y: .value(metric.title, day.value))
                                        .foregroundStyle(metric == .steps ? SleepPalette.teal : SleepPalette.rose).symbolSize(14)
                                }.chartXAxis(.hidden).chartYAxis(.hidden).frame(height: 44)
                                    .accessibilityLabel("最近 \(days.count) 个有效记录日的\(metric.title)变化")
                            }
                        }
                    }
                }
                if let age {
                    HStack(alignment: .firstTextBaseline) {
                        Text("探索性健康年龄").font(.subheadline)
                        Spacer()
                        Text("\(age.age)").font(.title.bold()).monospacedDigit() + Text(" 岁").font(.caption)
                    }
                    Text("自定义趋势估算，尚未验证，不代表真实身体年龄。\(age.date.formatted(.dateTime.month().day())) 更新；可在身体状态中查看计算依据。")
                        .font(.caption).foregroundStyle(SleepPalette.muted)
                }
            }.sheet(isPresented: $showsHealth) { GroveModuleContent(module: .health) }
        }
    }
}
