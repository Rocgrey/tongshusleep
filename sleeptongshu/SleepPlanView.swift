import SwiftUI

/// A single plan destination shared by tools and the user's assets.
struct SleepPlanView: View {
    @EnvironmentObject private var plan: SleepPlanStore
    @EnvironmentObject private var account: AccountStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var help: MetricHelp?
    @State private var notice: String?
    @State private var error: String?
    private var days: Int { plan.progress?.days ?? 0 }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                SleepPlanTestLabel()
                HStack {
                    Text("把好习惯，留给每个夜晚").font(.title2.weight(.semibold))
                    Spacer(minLength: 0)
                    Button { help = .init(title: "21 天打卡规则", body: Self.rules + "\n\n计日时区：" + (plan.ledger?.timeZoneID ?? TimeZone.current.identifier)) } label: {
                        Image(systemName: "info.circle").frame(width: 44, height: 44)
                    }.accessibilityLabel("打卡规则与领取说明")
                }
                AnyLayout(typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20)) : AnyLayout(HStackLayout(spacing: 24))) {
                    growth
                    counts
                }.frame(maxWidth: .infinity).padding(.vertical, 8)
                action
                if let notice { Label(notice, systemImage: "checkmark.circle.fill").font(.subheadline).foregroundStyle(SleepPalette.teal).accessibilityIdentifier("checkInNotice") }
                if let message = plan.message {
                    Label(message, systemImage: "exclamationmark.circle").font(.subheadline).foregroundStyle(SleepPalette.rose)
                    Button("重新读取打卡记录") { plan.load(service: account.client.serviceID, userID: account.session?.user.id) }.buttonStyle(GroveButtonStyle(.secondary))
                }
                HStack {
                    Text("21 格，记下每一次坚持").font(.headline)
                    Spacer()
                    Text("\(days) / 21").monospacedDigit().foregroundStyle(SleepPalette.teal).accessibilityIdentifier("planProgress")
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 3 : 7), spacing: 12) {
                    ForEach(0..<21) { index in dayCell(index) }
                }
                SleepMilestones(earned: Set([7,14,21].filter { days >= $0 }))
                if plan.progress?.isComplete == true { SleepPlanClaimView() }
                else {
                    HStack(spacing: 12) {
                        Image(systemName: "gift.fill").font(.title2).foregroundStyle(SleepPalette.teal)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("连续满 21 天，联系客服领取").font(.subheadline.weight(.semibold))
                            Text("领取内容由客服核实").font(.caption).foregroundStyle(SleepPalette.muted)
                        }
                    }.padding(.vertical, 8)
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("给今天一点放松").font(.headline)
                    NavigationLink { BreathingView() } label: { Label("跟着呼吸，慢下来", systemImage: "wind").frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(GroveButtonStyle(.secondary))
                    NavigationLink { WhiteNoiseView() } label: { Label("选一段喜欢的声音", systemImage: "music.note").frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(GroveButtonStyle(.secondary))
                }
                Text("21 天为习惯计划周期，不代表效果承诺").font(.caption).foregroundStyle(SleepPalette.muted)
            }.padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }.background { CanopyBackdrop() }.navigationTitle("21 天好睡眠").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
            .sheet(item: $help) { MetricHelpSheet(help: $0) }
            .alert("打卡暂未保存", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("知道了") { error = nil } } message: { Text(error ?? "") }
    }
    private var growth: some View { SleepPlanGrowth(days: days).frame(width: 162, height: 162) }
    private var counts: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(plan.progress?.isComplete == true ? "21 天，做到了" : "连续 \(days) 天").font(.title2.bold()).accessibilityIdentifier("planStreak")
            Label("\(plan.progress?.stars ?? 0) 星光", systemImage: "sparkles").font(.headline).foregroundStyle(SleepPalette.teal)
            Text(plan.now.formatted(.dateTime.month().day())).font(.caption).foregroundStyle(SleepPalette.muted)
        }.fixedSize(horizontal: false, vertical: true)
    }
    @ViewBuilder private var action: some View {
        if plan.progress?.isComplete == true {
            Label("连续打卡已完成", systemImage: "checkmark.seal.fill").font(.headline).foregroundStyle(SleepPalette.teal)
        } else {
            if plan.progress?.needsRestart == true {
                Label("上次中断了，今天重新出发", systemImage: "arrow.clockwise").font(.subheadline).foregroundStyle(SleepPalette.muted)
            }
            Button {
                do {
                    let result = try plan.checkIn()
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                        switch result {
                        case .checkedIn(let restarted): notice = restarted ? "新的第 1 天 · 星光 +10" : "今日已打卡 · 星光 +10"
                        case .alreadyCheckedIn: notice = "今天已经打过卡了"
                        case .completed: notice = "连续 21 天已完成"
                        }
                    }
                } catch { self.error = error.localizedDescription }
            } label: {
                Label(plan.progress?.checkedToday == true ? "今天已打卡" : "完成今日打卡", systemImage: plan.progress?.checkedToday == true ? "checkmark.circle.fill" : "checkmark.circle")
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
            }.buttonStyle(GroveButtonStyle(.primary)).accessibilityIdentifier("dailyCheckIn")
                .disabled(!plan.isReady || plan.progress?.checkedToday == true || plan.progress?.clockMovedBack == true)
            if plan.progress?.clockMovedBack == true { Text(SleepPlanError.clockMovedBack.localizedDescription).font(.caption).foregroundStyle(SleepPalette.rose) }
        }
    }
    private func dayCell(_ index: Int) -> some View {
        let entry = plan.progress.flatMap { $0.run.indices.contains(index) ? $0.run[index] : nil }
        return VStack(spacing: 5) {
            ZStack(alignment: .bottomTrailing) {
                Circle().fill(entry == nil ? SleepPalette.surface : SleepPalette.teal.opacity(0.18))
                Circle().strokeBorder(entry == nil ? SleepPalette.line : SleepPalette.teal, lineWidth: 1)
                Text("\(index + 1)").font(.subheadline.weight(.semibold)).foregroundStyle(SleepPalette.ink).frame(maxWidth: .infinity, maxHeight: .infinity)
                if entry != nil { Image(systemName: "checkmark.circle.fill").font(.caption).foregroundStyle(SleepPalette.teal).background(SleepPalette.surface, in: Circle()) }
            }.aspectRatio(1, contentMode: .fit)
            Text(entry.map { String($0.day.suffix(5)) } ?? "—").font(.caption2).foregroundStyle(SleepPalette.muted)
        }.accessibilityElement(children: .ignore).accessibilityLabel("第 \(index + 1) 天，" + (entry.map { "\($0.day) 已打卡" } ?? "待打卡"))
    }
    static let rules = "每天由你主动确认打卡一次，每次获得 10 星光。必须连续打卡 21 天；漏一天后，连续进度从下次打卡的第 1 天重新开始，累计星光和历史记录保留，不提供补签。7、14、21 天点亮对应里程碑。\n\n日期按首次打卡时的时区固定计算，跨时区出行不会多算一天；请保持手机日期与时间正确。完成 21 天后保留本轮成果，不重复发放星光。\n\n打卡是你对日常习惯的确认，不是设备测量结果，也不要求购买或使用安睡仪。记录按当前服务和账号保存在本机，暂不跨设备同步。星光用于记录坚持，没有现金价值；未开通自动兑换。\n\n连续满 21 天可前往官网的企业微信客服入口，向客服出示完成记录，核实领取内容。打开网页不代表领取成功，本机记录不是服务器核验凭证。"
}

struct SleepPlanEntry: View {
    @EnvironmentObject private var plan: SleepPlanStore
    var body: some View {
        NavigationLink { SleepPlanView() } label: {
            HStack(spacing: 16) {
                SleepPlanGrowth(days: plan.progress?.days ?? 0).frame(width: 66, height: 66)
                VStack(alignment: .leading, spacing: 5) {
                    Text("21 天好睡眠").font(.headline)
                    Text(plan.progress?.isComplete == true ? "已完成 · 联系客服领取" : "连续 \(plan.progress?.days ?? 0) 天 · " + (plan.progress?.checkedToday == true ? "今日已打卡" : "今日待打卡"))
                        .font(.caption).foregroundStyle(SleepPalette.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption)
            }.foregroundStyle(SleepPalette.ink).padding(16).background { CanopyCardSurface() }
        }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("sleepPlanEntry")
    }
}

struct SleepPlanGrowth: View {
    let days: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            Circle().stroke(SleepPalette.line, lineWidth: 7)
            Circle().trim(from: 0, to: CGFloat(min(21, max(0, days))) / 21)
                .stroke(SleepPalette.teal.gradient, style: StrokeStyle(lineWidth: 7, lineCap: .round)).rotationEffect(.degrees(-90))
            CanopyTreeArt().padding(12).opacity(days == 0 ? 0.55 : 1)
        }.padding(4).animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: days)
            .accessibilityElement(children: .ignore).accessibilityLabel("连续打卡 \(days) 天，目标 21 天")
    }
}

struct SleepMilestones: View {
    let earned: Set<Int>
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: typeSize.isAccessibilitySize ? 1 : 3), spacing: 16) {
            ForEach([7, 14, 21], id: \.self) { day in
                VStack(spacing: 10) {
                    Image(systemName: earned.contains(day) ? "seal.fill" : "seal").font(.largeTitle).foregroundStyle(earned.contains(day) ? SleepPalette.teal : SleepPalette.muted)
                        .overlay { if earned.contains(day) { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(SleepPalette.onAccent) } }
                    Text("\(day) 天").font(.headline)
                    Text(earned.contains(day) ? "已点亮" : "待点亮").font(.caption).foregroundStyle(SleepPalette.muted)
                }.padding(.vertical, 10).frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
            }
        }
    }
}

struct SleepPlanClaimView: View {
    @EnvironmentObject private var plan: SleepPlanStore
    var body: some View {
        if let note = plan.completionNote {
            VStack(alignment: .leading, spacing: 16) {
                Label("21 天的坚持，值得被看见", systemImage: "gift.fill").font(.headline)
                if let date = plan.progress?.run.last?.day { Text("完成于 \(date)").font(.caption).foregroundStyle(SleepPalette.muted) }
                Link(destination: SleepPlanStore.contactURL) { Label("前往企业微信客服领取", systemImage: "bubble.left.and.bubble.right.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(GroveButtonStyle(.primary)).accessibilityIdentifier("claimSleepPlan")
                ShareLink(item: note) { Label("分享完成记录", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(GroveButtonStyle(.secondary))
                    .accessibilityIdentifier("shareSleepPlan")
                Text("将打开官网客服入口，由客服核实领取事项").font(.caption).foregroundStyle(SleepPalette.muted)
            }.padding(.vertical, 12)
        }
    }
}

struct SleepAssetsView: View {
    @EnvironmentObject private var plan: SleepPlanStore
    @State private var help: MetricHelp?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                SleepPlanTestLabel()
                HStack {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("我的星光", systemImage: "sparkles").font(.headline)
                        Text("\(plan.progress?.stars ?? 0)").font(.system(size: 48, weight: .semibold, design: .rounded)).monospacedDigit().accessibilityIdentifier("sleepStars")
                        Text("来自 \(plan.ledger?.checkIns.count ?? 0) 次真实打卡").font(.caption).foregroundStyle(SleepPalette.muted)
                    }
                    Spacer()
                    CanopyBlockIcon(kind: 2).frame(width: 86, height: 86)
                }.padding(20).background { CanopyCardSurface() }
                HStack {
                    Text("坚持的足迹").font(.title2.weight(.semibold))
                    Spacer()
                    Button { help = .init(title: "睡眠资产说明", body: SleepPlanView.rules) } label: { Image(systemName: "info.circle").frame(width: 44, height: 44) }.accessibilityLabel("睡眠资产说明")
                }
                SleepMilestones(earned: plan.progress?.earnedMilestones ?? [])
                SleepPlanEntry()
                SleepPlanClaimView()
                if let message = plan.message { Text(message).font(.subheadline).foregroundStyle(SleepPalette.rose) }
                if let entries = plan.ledger?.checkIns, !entries.isEmpty {
                    DisclosureGroup("星光记录 · \(entries.count) 次") {
                        ForEach(Array(entries.suffix(60).reversed())) { item in
                            HStack { Label(item.day, systemImage: "checkmark.circle"); Spacer(); Text("+10").monospacedDigit().foregroundStyle(SleepPalette.teal) }.font(.subheadline).padding(.vertical, 8)
                        }
                        if entries.count > 60 { Text("显示最近 60 次，累计星光包含全部记录").font(.caption).foregroundStyle(SleepPalette.muted) }
                    }
                } else if plan.message == nil { Text("第一次打卡，就有第一束星光").font(.subheadline).foregroundStyle(SleepPalette.muted) }
            }.padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }.background { CanopyBackdrop() }.navigationTitle("睡眠资产").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
            .sheet(item: $help) { MetricHelpSheet(help: $0) }
    }
}

private struct SleepPlanTestLabel: View {
    var body: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing") { Text("打卡界面测试 · 非真实打卡").font(.caption).foregroundStyle(SleepPalette.muted) }
        #endif
    }
}
