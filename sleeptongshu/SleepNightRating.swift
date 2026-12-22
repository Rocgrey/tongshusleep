import SwiftUI

/// Presentation-only reference. Never persisted or sent as a device score.
struct SleepNightRating {
    let value: Int
    let asleepMinutes: Int
    let recordedSleepShare: Int

    init?(record: SleepRecord) {
        guard record.source != .sample, record.source != .phone, record.isVisible,
              record.hasSleepDuration, record.hasCompleteCoverage,
              (180...960).contains(record.asleepMinutes),
              (try? record.payload.validate()) != nil, record.inBedMinutes > 0 else { return nil }
        asleepMinutes = record.asleepMinutes
        recordedSleepShare = min(100, max(0, Int(Double(record.asleepMinutes) / Double(record.inBedMinutes) * 100)))
        let duration = min(100, Int(Double(asleepMinutes) / 480 * 100))
        value = Int((Double(duration) * 0.6 + Double(recordedSleepShare) * 0.4).rounded())
    }

    var title: String {
        value >= 85 ? "休息参考较好" : value >= 70 ? "休息参考尚可" : "今晚多留些休息时间"
    }
    var help: MetricHelp {
        .init(title: "一晚参考分", body: "这是 App 的 0–100 分个人记录参考，不是小米算法、设备原始评分、PSQI 或医学评价，也没有同龄排名。\n\n时长分 = 睡眠分钟 ÷ 480 × 100（取整数，上限 100）。参考分 = 时长分 × 60% + 记录内睡眠占比 × 40%，四舍五入。本晚睡眠 \(asleepMinutes) 分钟，记录内睡眠占比 \(recordedSleepShare)%，参考 \(value) 分。\n\n记录内睡眠占比只描述设备实际覆盖区间；设备可能从睡着后才开始记录，没有完整卧床记录时不能视为整晚睡眠效率。\n\n85 分及以上、70–84 分、70 分以下是 App 的展示分组，没有通用的及格线。深睡比例、血氧、心率、年龄及白天感受没有参与计分，分高不代表没有睡眠问题。8 小时是固定计分基准，不是人人必须达到的目标。\n\n只为连续覆盖、3–16 小时的实际睡眠记录计算；手机估算、示例、仅卧床、缺失区间不评分。结果仅在页面计算，不写入健康记录、不上传，不参与 PSQI 或身体年龄。科普参考，非诊断。")
    }
}

struct SleepNightRatingView: View {
    let rating: SleepNightRating?
    var isExample = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var help: MetricHelp?
    private var value: Int? { isExample ? 84 : rating?.value }

    var body: some View {
        AnyLayout(typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(spacing: 18))) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 4) {
                    Text("一晚参考分").font(.headline)
                    Button {
                        help = rating?.help ?? .init(title: "一晚参考分", body: isExample ? "这是固定的界面示例分数，非本人数据。不使用示例计算真实评分，不保存、不上传。" : "连续覆盖、3–16 小时的实际睡眠记录才显示参考分。缺少睡眠阶段、记录有空白或只有手机估算时不补造分数。科普参考，非诊断。")
                    } label: { Image(systemName: "info.circle").frame(width: 44, height: 44) }
                        .accessibilityLabel("参考分算法与限制")
                }
                Text(isExample ? "示例 · 非本人数据" : rating?.title ?? "记录不足，暂不评分")
                    .font(.subheadline.weight(.medium)).foregroundStyle(SleepPalette.ink)
                Text(isExample ? "仅展示评分样式" : "个人记录参考 · 非诊断")
                    .font(.caption).foregroundStyle(SleepPalette.muted)
            }.frame(maxWidth: .infinity, alignment: .leading)
            ZStack {
                Circle().stroke(SleepPalette.line, lineWidth: 10)
                if let value {
                    Circle().trim(from: 0, to: Double(value) / 100)
                        .stroke(AngularGradient(colors: [SleepPalette.deep, SleepPalette.rem, SleepPalette.mint], center: .center, startAngle: .degrees(0), endAngle: .degrees(360)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                VStack(spacing: 0) {
                    Text(value.map(String.init) ?? "—").font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit()
                    Text("/ 100").font(.caption).foregroundStyle(SleepPalette.muted)
                }
            }.frame(width: 116, height: 116).padding(6)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(isExample ? "示例参考分，非本人数据" : "一晚参考分")
                .accessibilityValue(value.map { "\($0) 分" } ?? "记录不足")
                .accessibilityIdentifier("sleepNightRatingValue")
        }.foregroundStyle(SleepPalette.ink)
            .accessibilityElement(children: .contain).accessibilityIdentifier("sleepNightRating")
            .sheet(item: $help) { MetricHelpSheet(help: $0) }
    }
}
