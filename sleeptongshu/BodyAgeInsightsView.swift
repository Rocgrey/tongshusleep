import SwiftUI
import Charts

struct BodyAgeInsightsView: View {
    let report: BodyAgeReport
    let actualAge: Int?
    let onHelp: () -> Void
    let onConfigure: () -> Void
    @State private var period = 30
    @State private var selectedDate: Date?
    @State private var help: MetricHelp?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var points: [BodyAgePoint] {
        let start = Calendar.current.date(byAdding: .day, value: -period, to: Calendar.current.startOfDay(for: .now))!
        return report.trend.filter { $0.date >= start }
    }
    private var selected: BodyAgePoint? {
        guard let selectedDate else { return points.last }
        return points.min { abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SleepPalette.Layout.section) {
            HStack {
                Label("身体年龄参考", systemImage: "figure.mind.and.body").font(.headline)
                Spacer(minLength: 0)
                Button(action: onHelp) { Image(systemName: "info.circle").frame(width: 44, height: 44) }
                    .accessibilityLabel("身体年龄参考怎么算").accessibilityIdentifier("fitnessAgeHelp")
            }
            AnyLayout(typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(spacing: 20))) {
                coverageRing
                VStack(alignment: .leading, spacing: 6) {
                    Text(report.estimate.map { "约\($0.age)" } ?? "等待了解你")
                        .font(.largeTitle.weight(.semibold)).monospacedDigit().foregroundStyle(SleepPalette.ink)
                        .accessibilityIdentifier("fitnessAgeValue")
                    Text("岁 · 探索性参考值").font(.caption).foregroundStyle(SleepPalette.muted)
                    Text(actualAge.map { "实际年龄 \($0) 岁" } ?? "实际年龄未填写")
                        .font(.subheadline).foregroundStyle(SleepPalette.muted)
                }
            }
            trend
            domains
            Text(report.estimate.map { "探索参考 · 尚未验证 · 截至 \($0.date.formatted(.dateTime.month().day()))" }
                 ?? (actualAge == nil ? "补充实际年龄后可估算" : "等待更多可用记录"))
                .font(.caption).foregroundStyle(SleepPalette.muted)
            Button(action: onConfigure) { Label("补充参考资料", systemImage: "person.crop.circle") }
                .buttonStyle(GroveButtonStyle(.secondary)).accessibilityIdentifier("configureFitnessAge")
            ForEach(BodyAgeDomain.allCases) { domain in
                VStack(alignment: .leading, spacing: 16) {
                    Label(domain.title, systemImage: domain.symbol).font(.headline).foregroundStyle(domain.tint)
                    ForEach(report.factors.filter { $0.domain == domain }) { factor in
                        factorRow(factor)
                        Divider()
                    }
                }
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("bodyAgeInsights")
            .sheet(item: $help) { MetricHelpSheet(help: $0) }
    }

    private var coverageRing: some View {
        ZStack {
            ForEach(Array(BodyAgeDomain.allCases.enumerated()), id: \.element.id) { index, domain in
                Circle().trim(from: 0.02, to: 0.98)
                    .stroke(domain.tint.opacity(0.15), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .frame(width: CGFloat(96 - index * 22), height: CGFloat(96 - index * 22))
                Circle().trim(from: 0.02, to: report.domainScores[domain].map { max(0.03, $0 / 100) } ?? 0.02)
                    .stroke(domain.tint, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .frame(width: CGFloat(96 - index * 22), height: CGFloat(96 - index * 22))
            }
        }.rotationEffect(.degrees(-90)).frame(width: 104, height: 104)
            .accessibilityLabel("睡眠恢复、日常活动和体能与体型三个部分，\(report.domainScores.count) 个部分有可评分数据")
    }

    private var trend: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("我的近期变化").font(.headline)
            Picker("趋势周期", selection: $period) {
                Text("近 7 天").tag(7); Text("近 30 天").tag(30)
            }.pickerStyle(.segmented).accessibilityIdentifier("bodyAgePeriod")
            if let actualAge, !points.isEmpty {
                Chart {
                    RuleMark(y: .value("实际年龄", actualAge)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .foregroundStyle(SleepPalette.muted).accessibilityLabel("实际年龄 \(actualAge) 岁")
                    ForEach(points) { point in
                        PointMark(x: .value("日期", point.date), y: .value("探索性年龄", point.age))
                            .foregroundStyle(SleepPalette.teal).symbolSize(point.date == selected?.date ? 90 : 38)
                            .accessibilityLabel(point.date.formatted(.dateTime.month().day()))
                            .accessibilityValue("探索性参考 \(point.age) 岁")
                    }
                }
                .chartYScale(domain: Double(max(17, actualAge - 4))...Double(actualAge + 4))
                .chartXScale(domain: trendRange)
                .chartXSelection(value: $selectedDate)
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) { value in
                    AxisValueLabel { if let date = value.as(Date.self) { Text(date.formatted(.dateTime.month().day())).font(.system(size: 11)) } }
                } }
                .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine().foregroundStyle(SleepPalette.line)
                    AxisValueLabel { if let age = value.as(Int.self) { Text("\(age)").font(.system(size: 11)) } }
                } }
                .frame(height: 180).accessibilityIdentifier("bodyAgeTrend")
                Label("圆点：探索性参考　虚线：实际年龄", systemImage: "chart.xyaxis.line")
                    .font(.caption).foregroundStyle(SleepPalette.muted)
                if let selected {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(selected.date.formatted(.dateTime.month().day())) · 约 \(selected.age) 岁")
                            .font(.subheadline.weight(.semibold)).accessibilityIdentifier("bodyAgeSelectedDay")
                        HStack(spacing: 12) {
                            dayButton("chevron.left", label: "上一条年龄记录", offset: -1)
                            dayButton("chevron.right", label: "下一条年龄记录", offset: 1)
                        }
                    }
                }
            } else {
                Label("尚无可计算的趋势", systemImage: "chart.xyaxis.line")
                    .font(.subheadline).foregroundStyle(SleepPalette.muted).frame(maxWidth: .infinity, minHeight: 120)
            }
        }
    }
    private var trendRange: ClosedRange<Date> {
        let end = Calendar.current.startOfDay(for: .now)
        return Calendar.current.date(byAdding: .day, value: -period, to: end)!...end
    }
    private func dayButton(_ symbol: String, label: String, offset: Int) -> some View {
        let index = points.firstIndex { $0.id == selected?.id } ?? 0
        let target = index + offset
        return Button { selectedDate = points[target].date } label: {
            Image(systemName: symbol).frame(width: 44, height: 44)
        }.buttonStyle(GroveButtonStyle(.secondary)).disabled(!points.indices.contains(target))
            .accessibilityLabel(label)
    }
    private var domains: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("三个部分，一起了解自己").font(.headline)
            ForEach(BodyAgeDomain.allCases) { domain in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label(domain.title, systemImage: domain.symbol).font(.subheadline).foregroundStyle(domain.tint)
                        Spacer(minLength: 0)
                        Text(report.domainScores[domain].map { "\(Int($0.rounded())) / 100" } ?? "—")
                            .font(.caption.monospacedDigit()).foregroundStyle(domain.tint)
                        Button(action: onHelp) { Image(systemName: "info.circle").frame(width: 44, height: 44) }
                            .accessibilityLabel("\(domain.title)指数说明")
                    }
                    if let score = report.domainScores[domain] {
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule().fill(domain.tint.opacity(0.13))
                                Capsule().fill(domain.tint).frame(width: max(0, geometry.size.width * score / 100))
                            }
                        }.frame(height: 8).accessibilityHidden(true)
                    }
                }
            }
        }
    }

    private func factorRow(_ factor: BodyAgeFactor) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: factor.symbol).font(.title3).foregroundStyle(factor.domain.tint)
                .frame(width: 32, height: 32).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(factor.title).font(.subheadline.weight(.medium))
                Text(factor.value.map { "\($0.formatted(.number.precision(.fractionLength(0...1)))) \(factor.unit)" } ?? "—")
                    .font(.headline).monospacedDigit()
            }.frame(maxWidth: .infinity, alignment: .leading)
                if factor.series.count >= 2, !typeSize.isAccessibilitySize {
                    Chart(factor.series) { day in
                        PointMark(x: .value("日期", day.date), y: .value(factor.title, day.value))
                            .foregroundStyle(factor.domain.tint).symbolSize(18)
                            .accessibilityLabel(day.date.formatted(.dateTime.month().day()))
                            .accessibilityValue("\(day.value.formatted(.number.precision(.fractionLength(0...1)))) \(factor.unit)")
                    }.chartYScale(domain: .automatic(includesZero: false))
                        .chartXAxis(.hidden).chartYAxis(.hidden).frame(width: 64, height: 36)
                        .accessibilityLabel("\(factor.title)已有日值，缺测不连线")
                }
                Button {
                    let status = factor.value == nil ? "未读取到记录" : factor.score == nil ? "背景参考，不重复计分" : "参与探索估算"
                    let date = factor.date.map { "\n最近 \($0.formatted(date: .abbreviated, time: .omitted)) · \(factor.count) 个记录日" } ?? ""
                    help = MetricHelp(title: factor.title, body: status + date + "\n\n" + factor.detail)
                } label: { Image(systemName: "info.circle").frame(width: 44, height: 44) }
                    .accessibilityLabel("\(factor.title)说明").accessibilityIdentifier("factorHelp-" + factor.id)
        }.accessibilityElement(children: .contain).accessibilityIdentifier("bodyAgeFactor-" + factor.id)
    }
}

extension BodyAgeDomain {
    var tint: Color {
        switch self { case .recovery: SleepPalette.recovery; case .activity: SleepPalette.teal; case .fitness: SleepPalette.rose }
    }
}
