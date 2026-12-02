import SwiftUI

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
    @State private var help: MetricHelp?
    private var practice: GrovePractice { .recommended(for: entry.result) }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("放松 5 分钟", systemImage: "sparkles").font(.headline)
                Spacer(minLength: 0)
                Button {
                    help = MetricHelp(title: "为什么推荐这个练习？", body: practice.note + "\n\n依据 \(entry.date.formatted(date: .abbreviated, time: .omitted)) 的自述回答整理。这是工具选择建议，不是诊断、分型或效果保证。自测不能得知深睡、快速眼动或每晚实际醒来次数。")
                } label: { Image(systemName: "info.circle").frame(width: 44, height: 44) }
                    .accessibilityLabel("练习推荐依据")
            }
            HStack(spacing: 16) {
                Image(systemName: "wind").font(.system(size: 32)).foregroundStyle(GroveColor.lavender.tint)
                    .frame(width: 64, height: 64).background(GroveColor.lavender.wash, in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 6) {
                    Text("跟着呼吸放松").font(.title3.bold())
                }
            }
            NavigationLink { BreathingView() } label: {
                Label("跟着呼吸，慢下来", systemImage: "play.fill").frame(maxWidth: .infinity)
            }.buttonStyle(GroveButtonStyle(.primary, color: GroveColor.lavender.tint))
                .accessibilityIdentifier("assessmentPractice")
            NavigationLink { WhiteNoiseView(initialNeed: entry.result.concerns.contains(.waking) ? .nightWaking : .beforeBed) } label: {
                Label("听一段睡眠曲", systemImage: "music.note").frame(maxWidth: .infinity)
            }.buttonStyle(GroveButtonStyle(.secondary))
        }.padding(.vertical, 8).sheet(item: $help) { MetricHelpSheet(help: $0) }
    }
}

struct GroveOpeningPresentation: ViewModifier {
    @EnvironmentObject private var routes: AppRoutes
    @AppStorage("canopyOnboardedV061") private var hasChosen = false
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.canopyForceStill) private var forceStill
    private var reduceMotion: Bool { systemReduceMotion || forceStill }
    @State private var visible = !ProcessInfo.processInfo.arguments.contains("-ui-testing") || ProcessInfo.processInfo.arguments.contains("-ui-testing-opening")
    func body(content: Content) -> some View {
        content.allowsHitTesting(!visible).accessibilityHidden(visible).overlay {
            if visible {
                CanopyOpeningView(needsOnboarding: !hasChosen) { route in
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { hasChosen = true; visible = false }
                    if let route { routes.receive(route) }
                }.transition(.opacity).zIndex(1)
                    .onAppear { if routes.target != nil { visible = false } }
            }
        }.onChange(of: routes.deliveryID) { _, _ in visible = false }
            .onChange(of: routes.target) { _, target in if target != nil { visible = false } }
    }
}
