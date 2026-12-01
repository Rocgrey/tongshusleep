import SwiftUI
import CryptoKit

/// Suggestions use only answers actually asked by PSQI, never inferred sleep stages.
enum GrovePractice: String, CaseIterable, Identifiable {
    case breathing, noise, goodnight
    var id: String { rawValue }
    static func recommended(for result: PSQIResult) -> Self {
        if result.concerns.contains(.onset) { return .breathing }
        if result.concerns.contains(.waking) { return .noise }
        return .goodnight
    }
    var title: String {
        switch self { case .breathing: "跟着呼吸放松"; case .noise: "听一段睡眠曲"; case .goodnight: "给今晚一个好收尾" }
    }
    var symbol: String {
        switch self { case .breathing: "wind"; case .noise: "music.note"; case .goodnight: "moon.stars.fill" }
    }
    var note: String {
        switch self {
        case .breathing: "你提到了入睡耗时较长，可以从短时放松开始。"
        case .noise: "你提到了夜间易醒，试试自己觉得舒服的声音。"
        case .goodnight: "从规律的睡前习惯开始，找到适合自己的节奏。"
        }
    }
}

struct GroveAssessmentRecommendation: View {
    let entry: PSQIEntry
    @EnvironmentObject private var routes: AppRoutes
    @State private var help: MetricHelp?
    private var practice: GrovePractice { .recommended(for: entry.result) }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("适合今晚的小练习", systemImage: "sparkles").font(.headline)
                Spacer(minLength: 0)
                Button {
                    help = MetricHelp(title: "为什么推荐这个练习？", body: practice.note + "\n\n依据 \(entry.date.formatted(date: .abbreviated, time: .omitted)) 的自述回答整理。这是工具选择建议，不是诊断、分型或效果保证。自测不能得知深睡、快速眼动或每晚实际醒来次数。")
                } label: { Image(systemName: "info.circle").frame(width: 44, height: 44) }
                    .accessibilityLabel("练习推荐依据")
            }
            HStack(spacing: 16) {
                Image(systemName: practice.symbol).font(.system(size: 32)).foregroundStyle(GroveColor.lavender.tint)
                    .frame(width: 64, height: 64).background(GroveColor.lavender.wash, in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 6) {
                    Text(practice.title).font(.title3.bold())
                    Text("来自你的自测 · \(entry.result.total) / 21").font(.caption).foregroundStyle(SleepPalette.muted)
                }
            }
            Button { routes.receive(practice.rawValue) } label: {
                Label("开始今晚的练习", systemImage: "play.fill").frame(maxWidth: .infinity)
            }.buttonStyle(GroveButtonStyle(.primary, color: GroveColor.lavender.tint))
                .accessibilityIdentifier("assessmentPractice")
        }.padding(.vertical, 8).sheet(item: $help) { MetricHelpSheet(help: $0) }
    }
}

struct GroveAssessmentSummary: View {
    @EnvironmentObject private var history: PSQIHistory
    @EnvironmentObject private var routes: AppRoutes
    var body: some View {
        Button { routes.receive("assessment") } label: {
            HStack(spacing: 16) {
                Image(systemName: "moon.zzz.fill").font(.title).foregroundStyle(GroveColor.lavender.tint)
                    .frame(width: 60, height: 64).background(GroveColor.lavender.wash, in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 5) {
                    Text(history.entries.first == nil ? "你的睡眠，值得被了解" : "看看自己的睡眠变化").font(.headline)
                    if let last = history.entries.first {
                        Text("上次 \(last.result.total) 分 · \(last.date.formatted(.dateTime.month().day()))")
                            .font(.caption).foregroundStyle(SleepPalette.muted)
                    } else { Text("18 项自测，找到今晚的起点").font(.caption).foregroundStyle(SleepPalette.muted) }
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.right").foregroundStyle(GroveColor.lavender.tint)
            }.foregroundStyle(SleepPalette.ink).padding(.vertical, 6).contentShape(Rectangle())
        }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("homeAssessment")
    }
}

/// A user-marked daily habit, not an inferred course completion or reward balance.
struct GroveTonightView: View {
    @EnvironmentObject private var routes: AppRoutes
    @EnvironmentObject private var account: AccountStore
    @State private var checked = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var day = Calendar.current.startOfDay(for: .now)
    private var storageKey: String {
        let identity = "\(account.client.serviceID)|\(account.session?.user.id.description ?? "local")|\(day.timeIntervalSince1970)"
        return "grovePracticeCheck-" + SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 16) {
                ZStack {
                    Circle().stroke(GroveColor.mint.wash, lineWidth: 7)
                    Circle().trim(from: 0, to: checked ? 1 : 0).stroke(GroveColor.mint.tint, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: checked ? "checkmark" : "leaf.fill").font(.title2).foregroundStyle(GroveColor.mint.tint)
                }.frame(width: 64, height: 64).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text("今晚的 15 分钟").font(.title2.bold())
                    Text(checked ? "已记下今晚的练习" : "学一点，再慢慢放松").font(.subheadline).foregroundStyle(SleepPalette.muted)
                }
            }
            HStack(spacing: 12) {
                planAction("学一点", time: "约 10 分钟", symbol: "play.rectangle.fill", color: .coral, route: "classroom")
                planAction("放松一下", time: "约 5 分钟", symbol: "wind", color: .lavender, route: "breathing")
                Button {
                    checked.toggle(); UserDefaults.standard.set(checked, forKey: storageKey)
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: checked ? "checkmark.seal.fill" : "checkmark.seal").font(.title2)
                        Text(checked ? "已练习" : "记一笔").font(.subheadline.weight(.semibold))
                        Text("自主记录").font(.caption2).foregroundStyle(SleepPalette.muted)
                    }.foregroundStyle(GroveColor.mint.tint).frame(maxWidth: .infinity, minHeight: 88)
                }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("tonightCheckIn")
                    .accessibilityValue(checked ? "已记录" : "未记录")
            }
        }.padding(.vertical, 8)
            .task(id: storageKey) { checked = UserDefaults.standard.bool(forKey: storageKey) }
            .onChange(of: scenePhase) { _, phase in if phase == .active { day = Calendar.current.startOfDay(for: .now) } }
            .accessibilityElement(children: .contain).accessibilityIdentifier("tonightPlan")
    }
    private func planAction(_ title: String, time: String, symbol: String, color: GroveColor, route: String) -> some View {
        Button { routes.receive(route) } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol).font(.title2).foregroundStyle(color.tint)
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(SleepPalette.ink)
                Text(time).font(.caption2).foregroundStyle(SleepPalette.muted)
            }.frame(maxWidth: .infinity, minHeight: 88)
        }.buttonStyle(GrovePressStyle())
    }
}

struct GroveOpeningPresentation: ViewModifier {
    @EnvironmentObject private var routes: AppRoutes
    @AppStorage("grovePurposeChosenV060") private var hasChosen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = !ProcessInfo.processInfo.arguments.contains("-ui-testing") || ProcessInfo.processInfo.arguments.contains("-ui-testing-opening")
    @State private var choosing = false
    func body(content: Content) -> some View {
        content.allowsHitTesting(!visible).accessibilityHidden(visible).overlay {
            if visible {
                GroveOpeningView(choosing: choosing) { route in
                    hasChosen = true; visible = false
                    if let route { routes.receive(route) }
                }.transition(.opacity).zIndex(1)
                    .task {
                        do { try await Task.sleep(for: .milliseconds(reduceMotion ? 300 : 1300)) } catch { return }
                        if routes.target != nil || hasChosen { withAnimation(.easeOut(duration: 0.2)) { visible = false } }
                        else { withAnimation(.easeOut(duration: 0.25)) { choosing = true } }
                    }
            }
        }.onChange(of: routes.deliveryID) { _, _ in visible = false }
            .onChange(of: routes.target) { _, target in if target != nil { visible = false } }
    }
}

private struct GroveOpeningView: View {
    let choosing: Bool
    let finish: (String?) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var cue = BreathingCuePlayer()
    @State private var appeared = false
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 24) {
                    HStack {
                        Button { cue.play(phase: 0) } label: { Image(systemName: "speaker.wave.2").frame(width: 44, height: 44) }
                            .accessibilityLabel("轻听开场音")
                        Spacer()
                        Button("跳过") { finish(nil) }.frame(minWidth: 44, minHeight: 44).accessibilityIdentifier("skipOpening")
                    }
                    Spacer(minLength: 12)
                    Image("kepu-02").resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 8))
                        .frame(maxWidth: 480).scaleEffect(appeared ? 1 : 0.94).opacity(appeared ? 1 : 0)
                        .accessibilityHidden(true)
                    Text("SleepGrove").font(.largeTitle.bold()).foregroundStyle(SleepPalette.ink)
                    Text("每天 15 分钟，还你一个好睡眠").font(.headline).multilineTextAlignment(.center).foregroundStyle(SleepPalette.teal)
                    if choosing {
                        VStack(spacing: 12) {
                            purpose("想了解睡眠", symbol: "book.closed.fill", route: "classroom", color: .coral)
                            purpose("睡眠正困扰着我", symbol: "moon.zzz.fill", route: "assessment", color: .lavender)
                            purpose("想开始改善", symbol: "leaf.fill", route: "goodnight", color: .mint)
                        }.accessibilityElement(children: .contain).accessibilityIdentifier("openingPurposes")
                    } else { ProgressView().frame(height: 44) }
                    Spacer(minLength: 24)
                }.padding(24).frame(maxWidth: 600).frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }.background(SleepPalette.background).onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.9)) { appeared = true } }
                .onDisappear { cue.stop() }
        }.background(SleepPalette.background).accessibilityIdentifier("groveOpening")
    }
    private func purpose(_ title: String, symbol: String, route: String, color: GroveColor) -> some View {
        Button { finish(route) } label: { Label(title, systemImage: symbol).frame(maxWidth: .infinity, minHeight: 28) }
            .buttonStyle(GroveButtonStyle(.secondary, color: color.tint))
    }
}
