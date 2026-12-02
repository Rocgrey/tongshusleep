import SwiftUI
import Charts

/// One projection powers both assessment landing and result pages.
struct PSQIReportData {
    let timeline: [PSQIEntry]
    let baseline: PSQIEntry?
    let current: PSQIEntry
    init(entry: PSQIEntry, history: [PSQIEntry]) {
        current = entry
        let compatible = history.filter { $0.algorithm == entry.algorithm && $0.id != entry.id && $0.date < entry.date && Self.radarValues($0) != nil }
            .sorted { $0.date < $1.date }
        baseline = compatible.first
        timeline = PSQIComparison(entry: entry,history: history).timeline
    }
    static func radarValues(_ entry: PSQIEntry) -> [Double]? {
        guard entry.result.components.count == 7, entry.result.components.allSatisfy({ (0...3).contains($0) }) else { return nil }
        return entry.result.components.map { Double($0)/3 }
    }
}

struct PSQIReportCard: View {
    let entry: PSQIEntry
    let history: [PSQIEntry]
    @State private var help: MetricHelp?
    @Environment(\.dynamicTypeSize) private var typeSize
    private var data: PSQIReportData { .init(entry: entry,history: history) }
    var body: some View {
        VStack(alignment: .leading,spacing: 18) {
            HStack {
                Text(data.baseline == nil ? "我的睡眠画像" : "复测报告").font(.title2.weight(.semibold))
                Spacer()
                Button {
                    help = MetricHelp(title: "自测变化怎么看？",body: "PSQI 总分 0–21 分，分数越高表示自述困扰越多，不是睡眠表现的百分制评分。折线只使用本账号实际完成的同一计分版本记录，最近最多 8 次；雷达以首份有效记录为虚线，本次为实线，七个方面各 0–3 分。\n\n没有复测时只展示本次，不生成历史或改善趋势。每次都回顾近 1 个月，相隔很近的问卷覆盖期会重叠；分数变化反映回答变化，不代表身体状态在一天内同幅度改变。\n\n仅作科普参考，不作诊断。")
                } label: { Image(systemName: "info.circle").frame(width: 44,height: 44) }.accessibilityLabel("复测报告说明")
            }
            if data.timeline.count > 1 {
                Chart(data.timeline) { point in
                    AreaMark(x: .value("自测时间",point.date),y: .value("PSQI",point.result.total))
                        .foregroundStyle(LinearGradient(colors: [SleepPalette.teal.opacity(0.22),SleepPalette.teal.opacity(0.01)],startPoint: .top,endPoint: .bottom))
                    LineMark(x: .value("自测时间",point.date),y: .value("PSQI",point.result.total)).foregroundStyle(SleepPalette.teal)
                    PointMark(x: .value("自测时间",point.date),y: .value("PSQI",point.result.total)).foregroundStyle(SleepPalette.teal)
                }.chartYScale(domain: 0...21).frame(height: 150).accessibilityLabel("本账号真实 PSQI 历史，最多最近 8 次，0 到 21 分")
                    .accessibilityIdentifier("psqiRealTrend")
            }
            PSQIRadar(current: entry,baseline: data.baseline).frame(height: typeSize.isAccessibilitySize ? 330 : 260)
                .accessibilityIdentifier("psqiRealRadar")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) { legend }
                VStack(alignment: .leading,spacing: 8) { legend }
            }
            Text(entry.date.formatted(date: .abbreviated,time: .shortened)).font(.caption).foregroundStyle(SleepPalette.muted)
            if data.baseline == nil { Text("完成下一次自测后，可对比变化").font(.caption).foregroundStyle(SleepPalette.muted) }
        }.padding(18).background { CanopyCardSurface() }.accessibilityElement(children: .contain)
            .accessibilityIdentifier("psqiHistoryComparison").sheet(item: $help) { MetricHelpSheet(help: $0) }
    }
    @ViewBuilder private var legend: some View {
        Label("本次 \(entry.result.total) 分",systemImage: "circle.fill").foregroundStyle(SleepPalette.teal)
        if let baseline = data.baseline {
            HStack(spacing: 6) {
                Rectangle().stroke(style: StrokeStyle(lineWidth: 1.5,dash: [3,3])).frame(width: 18,height: 1)
                Text("首测 \(baseline.result.total) 分")
            }.foregroundStyle(SleepPalette.muted)
        }
    }
}

private struct PSQIRadar: View {
    let current: PSQIEntry
    let baseline: PSQIEntry?
    @Environment(\.canopyRevision) private var revision
    @Environment(\.colorScheme) private var scheme
    private let names = ["质量","入睡","时长","效率","干扰","用药","日间"]
    var body: some View {
        Canvas { c,size in
            let center = CGPoint(x: size.width/2,y: size.height/2), radius = min(size.width,size.height)*0.34
            func point(_ i: Int,_ value: Double) -> CGPoint {
                let a = Double(i)*2 * .pi/7 - .pi/2
                return CGPoint(x: center.x+cos(a)*radius*value,y: center.y+sin(a)*radius*value)
            }
            func polygon(_ values: [Double]) -> Path {
                var p = Path(); for i in 0..<7 { if i == 0 { p.move(to: point(i,values[i])) } else { p.addLine(to: point(i,values[i])) } }; p.closeSubpath(); return p
            }
            for i in 1...3 { c.stroke(polygon(Array(repeating: Double(i)/3,count: 7)),with: .color(SleepPalette.line),lineWidth: 0.7) }
            for i in 0..<7 {
                var spoke = Path(); spoke.move(to: center); spoke.addLine(to: point(i,1)); c.stroke(spoke,with: .color(SleepPalette.line),lineWidth: 0.5)
                c.draw(Text(names[i]).font(.caption).foregroundColor(SleepPalette.muted),at: point(i,1.24))
            }
            if let baseline, let values = PSQIReportData.radarValues(baseline) { c.stroke(polygon(values),with: .color(SleepPalette.muted),style: StrokeStyle(lineWidth: 1.5,dash: [4,4])) }
            if let values = PSQIReportData.radarValues(current) {
                c.fill(polygon(values),with: .color(SleepPalette.teal.opacity(0.18))); c.stroke(polygon(values),with: .color(SleepPalette.teal),lineWidth: 2)
                for i in 0..<7 { let p = point(i,values[i]); c.fill(Path(ellipseIn: CGRect(x: p.x-3,y: p.y-3,width: 6,height: 6)),with: .color(SleepPalette.teal)) }
            }
        }.id(revision + (scheme == .dark ? "night" : "day"))
            .accessibilityElement(children: .ignore).accessibilityLabel("PSQI 七方面，本次实线" + (baseline == nil ? "" : "，首测虚线"))
            .accessibilityValue(PSQI.componentNames.enumerated().map { index,name in
                current.result.components.indices.contains(index) ? "\(name) \(current.result.components[index]) 分" : "\(name) 未记录"
            }.joined(separator: "，"))
    }
}
