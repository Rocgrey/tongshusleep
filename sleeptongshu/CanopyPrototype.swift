import SwiftUI
import Charts

enum CanopyScene: String, CaseIterable, Identifiable {
    case welcome, home, assessment, result, report, plan, tools, profile
    var id: String { rawValue }
    var title: String {
        switch self { case .welcome: "开机引导"; case .home: "夜间首页"; case .assessment: "睡眠自测"; case .result: "分型结果"; case .report: "复测报告"; case .plan: "21 天计划"; case .tools: "助眠工具"; case .profile: "我的星光" }
    }
}

/// Deliberately separate from PSQIHistory, SwiftData, account assets and health uploads.
struct CanopyDemoState {
    var answers: [Int?] = Array(repeating: nil, count: 4)
    var day = 1
    var checkedDays = Set<Int>()
    var stars = 0
    var redemptions = 0
    var complete: Bool { answers.allSatisfy { $0 != nil } }
    var experienceScore: Int? { complete ? answers.compactMap { $0 }.reduce(0,+) : nil }
    var category: String? {
        guard complete else { return nil }
        let values = answers.compactMap { $0 }, highest = values.max() ?? 0
        guard highest > 0 else { return "暂未报告明显困扰" }
        if values.filter({ $0 >= 2 }).count > 1 { return "M · 混合困扰" }
        return ["A · 入睡困难", "B · 夜间易醒", "C · 清晨早醒", "D · 睡得较浅"][values.firstIndex(of: highest)!]
    }
    @discardableResult mutating func checkIn() -> Bool {
        guard !checkedDays.contains(day) else { return false }
        checkedDays.insert(day); stars += 10; return true
    }
    mutating func redeem() -> Bool {
        guard stars >= 50 else { return false }; stars -= 50; redemptions += 1; return true
    }
}

struct CanopyNightHero: View {
    @State private var showsExperience = false
    @EnvironmentObject private var routes: AppRoutes
    var body: some View {
        VStack(alignment: .leading,spacing: 16) {
            HStack(alignment: .center,spacing: 12) {
                VStack(alignment: .leading,spacing: 10) {
                    Text("让今晚，轻一点").font(.title2.weight(.semibold)).foregroundStyle(SleepPalette.ink)
                    Text("在安静里，慢慢长出好睡眠").font(.subheadline).foregroundStyle(SleepPalette.muted)
                }.frame(maxWidth: .infinity,alignment: .leading)
                CanopyTreeArt().frame(width: 112,height: 116)
            }
            HStack {
                Button { routes.receive("assessment") } label: { Label("认识我的睡眠",systemImage: "arrow.right") }.buttonStyle(GroveButtonStyle(.primary))
                Spacer(minLength: 4)
                Button { showsExperience = true } label: { Image(systemName: "sparkles.rectangle.stack").frame(width: 44,height: 44) }
                    .accessibilityLabel("夜间交互体验").accessibilityIdentifier("canopyExperience")
            }
        }.padding(20).background { CanopyCardSurface() }
            .sheet(isPresented: $showsExperience) { NavigationStack { CanopyPrototypeView().toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { showsExperience = false } } } } }
    }
}

struct CanopyTreeArt: View {
    @Environment(\.canopyRevision) private var themeRevision
    var growth: Double = 1
    var body: some View {
        let _ = themeRevision
        Canvas { c,size in
            let p = CanopyTheme.palette.pigments, w = size.width, h = size.height
            let center = CGPoint(x: w*0.5,y: h*0.54)
            c.fill(Path(ellipseIn: CGRect(x: w*0.12,y: h*0.80,width: w*0.76,height: h*0.12)),with: .color(p[2].color.opacity(0.12)))
            var stem = Path(); stem.move(to: CGPoint(x: w/2,y: h*0.85)); stem.addQuadCurve(to: CGPoint(x: w*0.49,y: h*0.2),control: CGPoint(x: w*0.59,y: h*0.53))
            c.stroke(stem,with: .color(p[3].color),style: StrokeStyle(lineWidth: 5,lineCap: .round))
            for i in 0..<6 {
                let sign = i%2 == 0 ? -1.0 : 1.0, y = h*(0.29+Double(i/2)*0.17)
                let leaf = CGRect(x: center.x+(sign < 0 ? -w*0.34 : w*0.02),y: y,width: w*0.32,height: h*0.16*max(0.3,growth))
                c.fill(Path(roundedRect: leaf,cornerRadius: h*0.10),with: .color(p[i%2 == 0 ? 0 : 3].mix(p[2],0.18).color))
            }
            for i in 0..<5 {
                let x = w*[0.1,0.84,0.18,0.9,0.65][i], y = h*[0.19,0.11,0.63,0.55,0.02][i]
                c.fill(Path(ellipseIn: CGRect(x: x,y: y,width: 3,height: 3)),with: .color(p[3].color.opacity(0.65)))
            }
        }.accessibilityHidden(true)
    }
}

struct CanopyPrototypeView: View {
    @State private var scene = CanopyScene.home
    @State private var state = CanopyDemoState()
    @State private var question = 0
    @State private var toast: String?
    @State private var toastID = UUID()
    @State private var replay = false
    @State private var redeemConfirmation = false
    @State private var soundNeed = 0
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.canopyForceStill) private var forceStill
    private var reduceMotion: Bool { systemReduceMotion || forceStill }
    @Environment(\.dynamicTypeSize) private var typeSize
    private let prompts = ["躺下后，常常等很久才睡着？", "夜里醒来后，很难再次入睡？", "比希望的时间更早醒来？", "觉得睡得浅，休息不够？"]
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading,spacing: 22) {
                    Label("交互演示 · 非真实健康记录",systemImage: "info.circle").font(.caption).foregroundStyle(SleepPalette.muted).id("top")
                    HStack {
                        VStack(alignment: .leading,spacing: 6) {
                            Text("Sleep Canopy").font(.caption).foregroundStyle(SleepPalette.teal)
                            Text(scene.title).font(.largeTitle.weight(.semibold)).foregroundStyle(SleepPalette.ink)
                        }
                        Spacer()
                        CanopyBlockIcon(kind: CanopyScene.allCases.firstIndex(of: scene) ?? 0).frame(width: 52,height: 52)
                    }
                    sceneContent
                }.padding(22).frame(maxWidth: 600).frame(maxWidth: .infinity)
            }.background { CanopyBackdrop() }
                .onChange(of: scene) { _, _ in proxy.scrollTo("top",anchor: .top) }
        }.navigationTitle("夜间交互体验").navigationBarTitleDisplayMode(.inline)
            .foregroundStyle(SleepPalette.ink)
            .toolbar { ToolbarItem(placement: .topBarTrailing) {
                Menu { ForEach(CanopyScene.allCases) { target in Button(target.title) { scene = target } } } label: { Label("场景",systemImage: "square.grid.2x2") }.accessibilityIdentifier("canopyScenes")
            } }
            .overlay(alignment: .top) {
                if let toast {
                    Text(toast).font(.subheadline.weight(.medium)).padding(14).background { CanopyCardSurface() }.padding(.horizontal,22)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity)).accessibilityIdentifier("canopyToast")
                }
            }
            .task(id: toastID) { guard toast != nil else { return }; do { try await Task.sleep(for: .seconds(2.4)) } catch { return }; withAnimation(.easeOut(duration: 0.2)) { toast = nil } }
            .fullScreenCover(isPresented: $replay) { CanopyOpeningView(needsOnboarding: true) { _ in replay = false; scene = .home } }
            .confirmationDialog("兑换演示，不产生真实订单或发货",isPresented: $redeemConfirmation,titleVisibility: .visible) {
                Button("使用 50 演示星光") { showToast(state.redeem() ? "已兑换演示权益，星光 −50" : "还差一点星光，先去练习吧") }
            }
    }
    @ViewBuilder private var sceneContent: some View {
        switch scene {
        case .welcome:
            CanopyStoryScene(story: .cradle,still: true).frame(height: 240)
            Text("让每个夜晚，都被温柔接住").font(.title2)
            action("重看三步引导",symbol: "play.fill") { replay = true }
        case .home:
            HStack {
                VStack(alignment: .leading,spacing: 12) { Text("晚安，慢慢来").font(.title.bold()); Text("今晚的 15 分钟\n学一点，再放松一下").font(.subheadline).foregroundStyle(SleepPalette.muted) }
                Spacer(); CanopyTreeArt(growth: Double(state.checkedDays.count+1)/7).frame(width: 120,height: 156)
            }.padding(20).background { CanopyCardSurface() }
            HStack { stat("连击",value: "\(streak) 天"); stat("星光",value: "\(state.stars)") }
            action("开始认识睡眠",symbol: "checklist") { scene = .assessment }
            row("今晚的练习",detail: "15 分钟，给自己一点空间",kind: 0,target: .plan)
            row("复测与变化",detail: "折线与七维雷达示例",kind: 1,target: .report)
            row("让呼吸慢下来",detail: "呼吸练习与声音陪伴",kind: 2,target: .tools)
            Text("此处成长树与星光仅用于交互体验；正式睡眠数据请返回睡眠页查看。") .font(.caption).foregroundStyle(SleepPalette.muted)
        case .assessment:
            ProgressView(value: Double(question+1),total: 4).tint(SleepPalette.teal).animation(.easeOut(duration: 0.25),value: question)
            Text("4 题体验 \(question+1)/4 · 非 PSQI 计分").font(.caption).foregroundStyle(SleepPalette.muted)
            CanopyBlockIcon(kind: question).frame(width: 88,height: 88).frame(maxWidth: .infinity).padding(.vertical,16)
            Text(prompts[question]).font(.title2.weight(.semibold)).fixedSize(horizontal: false,vertical: true)
            ForEach(0..<4) { answer in
                Button { state.answers[question] = answer } label: {
                    HStack { Text(["没有", "偶尔", "经常", "几乎每天"][answer]); Spacer(); Image(systemName: state.answers[question] == answer ? "checkmark.circle.fill" : "circle") }.frame(maxWidth: .infinity)
                }.buttonStyle(GroveButtonStyle(.secondary)).accessibilityIdentifier("canopyAnswer-\(answer)")
            }
            HStack {
                Button("上一题") { question -= 1 }.disabled(question == 0).buttonStyle(GroveButtonStyle(.secondary))
                Spacer()
                Button(question == 3 ? "查看结果" : "下一题") { if question == 3 { scene = .result } else { question += 1 } }.buttonStyle(GroveButtonStyle(.primary)).disabled(state.answers[question] == nil).accessibilityIdentifier("canopyNextQuestion")
            }
        case .result:
            if let score = state.experienceScore, let category = state.category {
                VStack(spacing: 14) {
                    Text("\(score)").font(.system(size: 64,weight: .light,design: .rounded)).monospacedDigit()
                    Text("体验困扰分 / 12 · 越低表示自述困扰越少").font(.caption).foregroundStyle(SleepPalette.muted)
                    Text(category).font(.title2.weight(.semibold))
                }.frame(maxWidth: .infinity).padding(24).background { CanopyCardSurface() }.canopyReveal(order: 0)
                Text("科普性归类，非医学诊断。四题只是交互体验；正式评估请使用底部“测睡眠”的完整 PSQI。").font(.caption).foregroundStyle(SleepPalette.muted)
                VStack(alignment: .leading,spacing: 14) {
                    Label("为什么越想睡，越难放松？",systemImage: "lightbulb").font(.headline)
                    Text("压力、作息与睡前习惯都可能影响休息。先观察自己的规律，不必追求一晚就改变。")
                    Text("科普参考").font(.caption).foregroundStyle(SleepPalette.muted)
                }.groveWash(.mint).canopyReveal(order: 1)
                row("01 · 认识睡眠",detail: "先记下自己的感受",kind: 1,target: .report).canopyReveal(order: 2)
                row("02 · 放松五分钟",detail: "跟随 4-7-8 呼吸",kind: 2,target: .tools).canopyReveal(order: 3)
                row("03 · 建立小习惯",detail: "21 天是计划周期，非疗效承诺",kind: 0,target: .plan).canopyReveal(order: 4)
                action("回看回答与复测",symbol: "arrow.counterclockwise") { question = 0; scene = .assessment }
            } else { emptyAssessment }
        case .report:
            Text("示例图表 · 不代表你的真实测评分数").font(.caption).foregroundStyle(SleepPalette.muted)
            Chart {
                ForEach(Array([12,10,9,7,8,6].enumerated()),id: \.offset) { i, value in
                    AreaMark(x: .value("次序",i+1),y: .value("示例体验分",value)).foregroundStyle(LinearGradient(colors: [SleepPalette.teal.opacity(0.3),SleepPalette.teal.opacity(0.02)],startPoint: .top,endPoint: .bottom))
                    LineMark(x: .value("次序",i+1),y: .value("示例体验分",value)).interpolationMethod(.monotone).foregroundStyle(SleepPalette.teal)
                    PointMark(x: .value("次序",i+1),y: .value("示例体验分",value)).foregroundStyle(SleepPalette.teal)
                }
            }.chartYScale(domain: 0...12).frame(height: 180).padding(18).background { CanopyCardSurface() }.accessibilityLabel("示例趋势，六次体验分为12、10、9、7、8、6")
            Text("PSQI 七维形态示例").font(.headline)
            CanopyRadar().frame(height: 290).padding(8).background { CanopyCardSurface() }
            HStack { Label("首测示例",systemImage: "minus"); Label("复测示例",systemImage: "circle.fill") }.font(.caption).foregroundStyle(SleepPalette.muted)
            Text("雷达仅演示七维图形，未使用四题生成 PSQI 分项；真实 PSQI 报告仍依据完整问卷。") .font(.caption).foregroundStyle(SleepPalette.muted)
            action("再体验一次",symbol: "arrow.clockwise") { question = 0; scene = .assessment }
        case .plan:
            HStack { stat("连击",value: "\(streak) 天"); stat("星光",value: "\(state.stars)"); stat("里程碑",value: "\(state.checkedDays.count/7) / 3") }
            Text("第 \(state.day) 天 · 21 天慢慢来").font(.title2.weight(.semibold))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()),count: typeSize.isAccessibilitySize ? 3 : 7),spacing: 10) {
                ForEach(1...21,id: \.self) { day in
                    VStack(spacing: 5) {
                        Image(systemName: state.checkedDays.contains(day) ? "checkmark.seal.fill" : [7,14,21].contains(day) ? "gift" : "circle.dotted")
                        Text("\(day)").font(.caption.monospacedDigit())
                    }.foregroundStyle(state.checkedDays.contains(day) ? SleepPalette.teal : SleepPalette.muted).frame(maxWidth: .infinity,minHeight: 54).background { CanopyCardSurface() }
                }
            }
            action(state.checkedDays.contains(state.day) ? "今天已打卡" : "完成今日练习",symbol: "checkmark") {
                if state.checkIn() { showToast("练习已记下 · 连击 +1 · 星光 +10") }
            }.disabled(state.checkedDays.contains(state.day))
            Button("体验下一天") { if state.day < 21 { state.day += 1 } }.buttonStyle(GroveButtonStyle(.secondary)).disabled(state.day >= 21)
            Text("计划周期，非疗效承诺。演示日历不写入正式练习记录。") .font(.caption).foregroundStyle(SleepPalette.muted)
            row("打开助眠工具",detail: "练习由你自主开始",kind: 2,target: .tools)
        case .tools:
            NavigationLink { BreathingView() } label: { toolRow("4-7-8 呼吸",detail: "4 秒吸气 · 7 秒屏息 · 8 秒呼气",kind: 0) }.buttonStyle(GrovePressStyle())
            Picker("今晚想照顾的感受",selection: $soundNeed) { Text("入睡慢").tag(0); Text("夜里醒").tag(1); Text("醒得早").tag(2); Text("睡得浅").tag(3) }.pickerStyle(.segmented)
            Text(["可以试试月光琴语、毡音晚安。", "可以试试檐下细雨、深沉棕噪。", "可以试试缓潮海岸、低笛暮色。", "可以试试颂钵长息、松间轻风。"][soundNeed]).font(.subheadline).foregroundStyle(SleepPalette.muted)
            NavigationLink { WhiteNoiseView() } label: { toolRow("入睡前 · 慢一点",detail: "24 种原创音乐、自然音景与柔和噪声",kind: 3) }.buttonStyle(GrovePressStyle())
            NavigationLink { GoodnightView() } label: { toolRow("夜醒时 · 轻一点",detail: "晚安卡与安静练习",kind: 2) }.buttonStyle(GrovePressStyle())
            Text("按自己的节奏呼吸，不适时停止；声音不会自动开始。") .font(.caption).foregroundStyle(SleepPalette.muted)
        case .profile:
            CanopyBlockIcon(kind: 3).frame(width: 96,height: 96).frame(maxWidth: .infinity).padding(.vertical,20)
            HStack { stat("我的星光",value: "\(state.stars)"); stat("演示兑换",value: "\(state.redemptions) 次") }
            action("电极片兑换 · 50 演示星光",symbol: "gift") { redeemConfirmation = true }
            Text("仅演示兑换交互，不是账号资产，不产生真实订单。") .font(.caption).foregroundStyle(SleepPalette.muted)
            row("继续 21 天计划",detail: "完成练习，积累一点星光",kind: 0,target: .plan)
            row("复测提醒",detail: "在正式提醒页自主设置时间",kind: 1,target: .report)
            NavigationLink("打开正式提醒设置") { ReminderSettingsView() }.buttonStyle(GroveButtonStyle(.secondary))
        }
    }
    private var streak: Int {
        var count = 0, cursor = state.checkedDays.contains(state.day) ? state.day : state.day-1
        while state.checkedDays.contains(cursor) { count += 1; cursor -= 1 }; return count
    }
    private var emptyAssessment: some View {
        VStack(spacing: 18) { CanopyBlockIcon(kind: 1).frame(width: 90,height: 90); Text("先回答四道体验题"); action("开始体验",symbol: "arrow.right") { scene = .assessment } }.frame(maxWidth: .infinity).padding(24)
    }
    private func stat(_ title: String,value: String) -> some View {
        VStack(spacing: 8) { Text(value).font(.title3.weight(.semibold)); Text(title).font(.caption).foregroundStyle(SleepPalette.muted) }.frame(maxWidth: .infinity,minHeight: 78).padding(8).background { CanopyCardSurface() }
    }
    private func action(_ title: String,symbol: String,perform: @escaping () -> Void) -> some View {
        Button(action: perform) { Label(title,systemImage: symbol).frame(maxWidth: .infinity) }.buttonStyle(GroveButtonStyle(.primary))
    }
    private func toolRow(_ title: String,detail: String,kind: Int) -> some View {
        HStack(spacing: 14) { CanopyBlockIcon(kind: kind).frame(width: 48,height: 48); VStack(alignment: .leading,spacing: 6) { Text(title).font(.headline); Text(detail).font(.caption).foregroundStyle(SleepPalette.muted) }; Spacer(minLength: 0); Image(systemName: "arrow.right") }.padding(18).foregroundStyle(SleepPalette.ink).background { CanopyCardSurface() }
    }
    private func row(_ title: String,detail: String,kind: Int,target: CanopyScene) -> some View {
        Button { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { scene = target } } label: { toolRow(title,detail: detail,kind: kind) }.buttonStyle(GrovePressStyle())
    }
    private func showToast(_ text: String) { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { toast = text; toastID = UUID() }; UIAccessibility.post(notification: .announcement,argument: text) }
}

private struct CanopyRadar: View {
    @Environment(\.canopyRevision) private var themeRevision
    private let labels = ["睡眠质量","入睡时间","睡眠时长","睡眠效率","睡眠干扰","助眠用药","日间状态"]
    var body: some View {
        let _ = themeRevision
        Canvas { c,size in
            let center = CGPoint(x: size.width/2,y: size.height/2), radius = min(size.width,size.height)*0.31
            func point(_ i: Int,_ value: Double) -> CGPoint {
                let a = Double(i)*2 * .pi/7 - .pi/2
                return CGPoint(x: center.x+cos(a)*radius*value,y: center.y+sin(a)*radius*value)
            }
            func polygon(_ values: [Double]) -> Path {
                var path = Path(); for i in 0..<7 { if i == 0 { path.move(to: point(i,values[i])) } else { path.addLine(to: point(i,values[i])) } }; path.closeSubpath(); return path
            }
            for ring in 1...3 { c.stroke(polygon(Array(repeating: Double(ring)/3,count: 7)),with: .color(SleepPalette.line),lineWidth: 0.7) }
            for i in 0..<7 {
                var spoke = Path(); spoke.move(to: center); spoke.addLine(to: point(i,1)); c.stroke(spoke,with: .color(SleepPalette.line),lineWidth: 0.5)
                c.draw(Text(labels[i]).font(.caption2).foregroundColor(SleepPalette.muted),at: point(i,1.3))
            }
            let before = polygon([1,0.8,0.7,0.9,0.7,0.3,0.8]), after = polygon([0.5,0.5,0.4,0.6,0.3,0.1,0.5])
            c.stroke(before,with: .color(SleepPalette.muted),style: StrokeStyle(lineWidth: 1.5,dash: [4,4]))
            c.fill(after,with: .color(SleepPalette.teal.opacity(0.20))); c.stroke(after,with: .color(SleepPalette.teal),lineWidth: 2)
        }.accessibilityLabel("PSQI 七维雷达示例；首测虚线，复测实线，非实际问卷记录")
    }
}

private struct CanopyReveal: ViewModifier {
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.canopyForceStill) private var forceStill
    private var reduceMotion: Bool { systemReduceMotion || forceStill }
    @State private var appeared = false
    func body(content: Content) -> some View {
        content.opacity(reduceMotion || appeared ? 1 : 0).offset(y: reduceMotion || appeared ? 0 : 12)
            .onAppear { withAnimation(reduceMotion ? nil : .timingCurve(0.2,0.8,0.2,1,duration: 0.3).delay(Double(order)*0.07)) { appeared = true } }
    }
}
private extension View { func canopyReveal(order: Int) -> some View { modifier(CanopyReveal(order: order)) } }
