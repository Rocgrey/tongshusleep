import Foundation

enum BodyAgeDomain: String, CaseIterable, Identifiable {
    case recovery, activity, fitness
    var id: String { rawValue }
    var title: String {
        switch self { case .recovery: "睡眠恢复"; case .activity: "日常活动"; case .fitness: "体能与体型" }
    }
    var symbol: String {
        switch self { case .recovery: "moon.stars.fill"; case .activity: "figure.run"; case .fitness: "heart.fill" }
    }
}

struct BodyAgeFactor: Identifiable, Equatable {
    var id: String
    var title: String
    var symbol: String
    var domain: BodyAgeDomain
    var value: Double?
    var unit: String
    var date: Date?
    var count: Int
    var score: Double?
    var detail: String
    var series: [HealthDay] = []
}

struct BodyAgePoint: Identifiable {
    var date: Date
    var age: Int
    var id: Date { date }
}

struct BodyAgeReport {
    var estimate: ExploratoryAgeEstimate?
    var factors: [BodyAgeFactor]
    var trend: [BodyAgePoint]
    var domainScores: [BodyAgeDomain: Double]
}

/// A transparent lifestyle index, not a biological-age model. Never fills absent days with zero.
enum BodyAgeAnalysis {
    static let version = "lifestyle-domains-v3"
    static let references: [SleepReference] = [
        .init(title: "《通过运动测试建立的心肺能力参考标准》（译名）", originalTitle: FitnessAge.referenceTitle, author: FitnessAge.referenceAuthors),
        .init(title: "《身体活动、久坐时间与总体死亡风险的关联》（译名）", originalTitle: "Dose-response associations between accelerometry measured physical activity and sedentary time and all cause mortality: systematic review and harmonised meta-analysis", author: "U. Ekelund、J. Tarp、J. Steene-Johannessen 等，2019"),
        .init(title: "《力量训练与死亡风险》（译名）", originalTitle: "Resistance Training and Mortality Risk: A Systematic Review and Meta-analysis", author: "P. Shailendra、K. L. Baldock、L. S. K. Li、J. A. Bennie、T. Boyle，2022"),
        .init(title: "《睡眠规律与睡眠时长的长期健康关联》（译名）", originalTitle: "Sleep regularity is a stronger predictor of mortality risk than sleep duration: A prospective cohort study", author: "D. P. Windred、A. C. Burns、J. M. Lane 等，2024"),
        .init(title: "《睡眠时长与总体死亡及心血管事件的关系》（译名）", originalTitle: "Relationship of Sleep Duration With All-Cause Mortality and Cardiovascular Events: A Systematic Review and Dose-Response Meta-Analysis of Prospective Cohort Studies", author: "J. Yin、X. Jin、Z. Shan 等，2017"),
        .init(title: "《体脂与总体死亡风险》（译名）", originalTitle: "Body fat and risk of all-cause mortality: a systematic review and dose-response meta-analysis of prospective cohort studies", author: "A. Jayedi、T. A. Khan、D. Aune、A. Emadi、S. Shab-Bidar，2022"),
        .init(title: "《静息心率与总体及心血管死亡风险》（译名）", originalTitle: "Resting heart rate and all-cause and cardiovascular mortality in the general population: a meta-analysis", author: "D. Zhang、X. Shen、X. Qi，2016"),
        .init(title: "《身体活动与久坐行为指南》", originalTitle: "WHO guidelines on physical activity and sedentary behaviour", author: "世界卫生组织，2020")
    ]
    static let explanation = "身体年龄参考把近期生活记录整理成一个探索性数值，方便观察自己；它不是全身生物年龄，实验估算，尚未经过验证。\n\n每日只使用此前已结束的自然日。睡眠、步数、运动分钟及静息心率使用近 7 天已有日值的均值，至少一条即可参与；缺失日期不补零。最大摄氧量、BMI、体脂率取近 30 天日值中位数，身高体重取近 90 天最近记录。普通心率、血氧、呼吸率、血压、距离、能量和身高体重作为背景展示，不随意换成几岁。\n\n分数为自定义 20～80：睡眠以 7.5 小时为中心，每偏离 1 小时扣 18 分（起点 100）；步数按 8,000 步对应 80 分；静息心率从 50 次/分起每高 1 次扣 1.2 分（起点 100），低于 40 不评分；HRV 与此前 30 天至少 7 个日值的中位数比较，每变化 1% 对应 1 分（起点 50）。睡眠规律性使用近 7 天至少 3 晚主睡眠的入睡及结束时刻离散程度，跨午夜按环形时钟处理，每偏离 1 小时扣 30 分（起点 80），不是研究中的睡眠规律指数。\n\n日常活动优先采用系统运动分钟，其次采用无重叠训练时长，均按日均 30 分钟对应 80 分；再无则用步数。三者不叠加。力量训练按近 7 天有记录的不同训练日计算，每周 2 天对应 80 分，少于 2 天每少一天减 30 分；没有训练记录不视作零训练。跑步和骑行是训练的细分展示，不再次加分；不猜测运动强度或心率区间。\n\n最大摄氧量使用 FRIEND 参考组换算的心肺参考年龄与实际年龄之差（50 分起，每岁 2 分）；没有参考分组不评分。BMI 在 18.5～24.9 为 65 分，向两侧每偏离 1 扣 6 分；体脂率只在 20～79 岁且有参考分组时采用宽泛成人范围（男性 10%～25%、女性 20%～35%）作探索性比较，范围内 65 分，向两侧每偏离 1% 扣 2 分；这不是个人目标或疾病阈值。BMI 与体脂率先合成一项，不重复增加体型权重。不从不同日期的身高体重拼造 BMI。\n\n睡眠与规律性先合成睡眠恢复分；运动与力量训练合成活动分；静息心率、HRV、最大摄氧量和体型合成体能分。各分数仅对已有项求均值，再对已有部分等权平均，至少两项可评分因素才显示估算。每偏离 50 分 10 分，年龄反向调整 1 岁，最多上下 3 岁，最低 18 岁。并非测得的衰老或逆龄速度，也不保证低于实际年龄。\n\n近 30 天图上的每一天都重新按当时可见的记录计算，空白不连线；窗口、设备、权限或可用因素改变会影响比较。文献说明生活因素与健康的关联，并没有验证本 App 的权重、分数或年龄换算。"

    static func report(_ input: [HealthMetric: [HealthDay]], actualAge: Int?, sex: HealthReferenceSex = .unspecified,
                       workouts: [HealthWorkoutRecord] = [], sleep: [SleepPayload] = [], now: Date,
                       calendar: Calendar = .current, includeTrend: Bool = true) -> BodyAgeReport {
        let cutoff = calendar.startOfDay(for: now)
        func recent(_ metric: HealthMetric, _ count: Int) -> [HealthDay] {
            let start = calendar.date(byAdding: .day, value: -count, to: cutoff)!
            let valid = (input[metric] ?? []).filter { $0.date >= start && $0.date < cutoff && $0.count > 0 && metric.accepts($0.value) }
            return Dictionary(grouping: valid, by: { calendar.startOfDay(for: $0.date) }).map { date, values in
                HealthDay(date: date, value: HealthOverviewAnalysis.median(values.map(\.value))!, count: 1)
            }.sorted { $0.date < $1.date }
        }
        func bounded(_ value: Double) -> Double { min(80, max(20, value)) }
        var factors: [BodyAgeFactor] = []
        func add(_ metric: HealthMetric, domain: BodyAgeDomain, window: Int = 7,
                 detail: String, scoring: ((Double) -> Double?)? = nil) {
            let rows = recent(metric, window)
            let value: Double? = rows.isEmpty ? nil : window == 90 ? rows.last?.value : window == 30
                ? HealthOverviewAnalysis.median(rows.map(\.value)) : rows.map(\.value).reduce(0, +) / Double(rows.count)
            factors.append(.init(id: metric.rawValue, title: metric.title, symbol: metric.symbol, domain: domain,
                                 value: value, unit: metric.unit, date: rows.last?.date, count: rows.count,
                                 score: value.flatMap { scoring?($0) }.map(bounded), detail: detail, series: rows))
        }
        add(.sleep, domain: .recovery, detail: "近 7 天已有睡眠日的平均时长；仅睡着时间，不含卧床。") { 100 - abs($0 - 7.5) * 18 }

        // One main episode per end day. Naps and bed-only records never define bedtime regularity.
        let sleepStart = calendar.date(byAdding: .day, value: -7, to: cutoff)!
        let nights = Dictionary(grouping: sleep.filter { $0.end >= sleepStart && $0.end < cutoff && $0.segments.contains { $0.stage.isAsleep } },
                                by: { calendar.startOfDay(for: $0.end) }).values.compactMap { group in
            group.max { asleepSeconds($0) < asleepSeconds($1) }
        }
        let clocks = nights.compactMap { record -> (Double, Double)? in
            let intervals = record.segments.filter { $0.stage.isAsleep }.sorted { $0.start < $1.start }
            guard let start = intervals.first?.start, let end = intervals.last?.end, asleepSeconds(record) >= 3 * 3600 else { return nil }
            func hour(_ date: Date) -> Double { Double(calendar.component(.hour, from: date)) + Double(calendar.component(.minute, from: date)) / 60 }
            return (hour(start), hour(end))
        }
        let regularity = clocks.count >= 3 ? (clockDeviation(clocks.map(\.0)) + clockDeviation(clocks.map(\.1))) / 2 : nil
        factors.append(.init(id: "regularity", title: "睡眠规律", symbol: "clock.fill", domain: .recovery,
                             value: regularity.map { $0 * 60 }, unit: "分钟波动", date: nights.map(\.end).max(), count: clocks.count,
                             score: regularity.map { bounded(80 - $0 * 30) }, detail: "近 7 天至少 3 晚主睡眠，比较入睡与起床时刻；越稳定越好。"))
        add(.steps, domain: .activity, detail: "近 7 天有效记录日的日均；真实 0 步保留，无记录不补零。") { $0 / 8_000 * 80 }
        add(.exercise, domain: .activity, detail: "近 7 天已有运动日的平均分钟；与步数和训练择一计分。") { $0 / 30 * 80 }

        // Prefer longer records when devices overlap. Never add a duplicated workout twice.
        let unique = Dictionary(workouts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }).values
        var accepted: [HealthWorkoutRecord] = []
        for record in unique.sorted(by: { $0.minutes == $1.minutes ? $0.id < $1.id : $0.minutes > $1.minutes }) {
            guard record.start >= sleepStart, record.end <= cutoff, record.end > record.start,
                  record.minutes.isFinite, record.minutes > 0, record.minutes <= record.end.timeIntervalSince(record.start) / 60 + 0.1,
                  calendar.isDate(record.start, inSameDayAs: record.end.addingTimeInterval(-0.001)),
                  !accepted.contains(where: { $0.start < record.end && record.start < $0.end }) else { continue }
            accepted.append(record)
        }
        func training(_ id: String, title: String, symbol: String, filter: (HealthWorkoutRecord) -> Bool, scored: Bool = false) {
            let rows = accepted.filter(filter)
            let dayCount = Set(rows.map { calendar.startOfDay(for: $0.start) }).count
            let value = rows.isEmpty ? nil : rows.map(\.minutes).reduce(0, +)
            let score = scored ? value.map { _ in bounded(80 - Double(max(0, 2 - dayCount)) * 30) } : nil
            factors.append(.init(id: id, title: title, symbol: symbol, domain: .activity, value: value, unit: "分钟 / 7 天",
                                 date: rows.map(\.end).max(), count: dayCount, score: score,
                                 detail: scored ? "力量训练按有记录的训练日计分；不推断没有记录的日期。" : "近 7 天去重后的训练时长；跑步、骑行属于训练细分，不重复加分。",
                                 series: Dictionary(grouping: rows, by: { calendar.startOfDay(for: $0.start) }).map { date, entries in
                                     HealthDay(date: date, value: entries.map(\.minutes).reduce(0, +), count: entries.count)
                                 }.sorted { $0.date < $1.date }))
        }
        training("training", title: "体能训练", symbol: "figure.mixed.cardio", filter: { _ in true })
        training("running", title: "跑步训练", symbol: "figure.run", filter: { ($0.activity ?? $0.title) == "跑步" })
        training("cycling", title: "骑行训练", symbol: "figure.outdoor.cycle", filter: { ($0.activity ?? $0.title) == "骑行" })
        training("strength", title: "力量训练", symbol: "dumbbell.fill", filter: { ($0.activity ?? $0.title) == "力量训练" }, scored: true)
        if let index = factors.firstIndex(where: { $0.id == "training" }), let minutes = factors[index].value {
            factors[index].score = bounded(minutes / Double(max(1, factors[index].count)) / 30 * 80)
        }
        add(.distance, domain: .activity, detail: "步行与跑步距离，用于理解活动背景；不与步数重复计分。")
        add(.activeEnergy, domain: .activity, detail: "活动消耗与运动高度相关，仅作背景，不重复加分。")
        add(.restingEnergy, domain: .fitness, detail: "静息能量受体型和设备估算影响，不以越低或越高计分。")
        add(.restingHeart, domain: .fitness, detail: "使用专门的静息心率记录；过低不自动视作更好。") { $0 >= 40 ? 100 - max(0, $0 - 50) * 1.2 : nil }
        let baselineEnd = calendar.date(byAdding: .day, value: -7, to: cutoff)!
        let baselineStart = calendar.date(byAdding: .day, value: -30, to: baselineEnd)!
        let baselineDays = (input[.hrv] ?? []).filter { $0.date >= baselineStart && $0.date < baselineEnd && $0.count > 0 && HealthMetric.hrv.accepts($0.value) }
        let baseline = Dictionary(grouping: baselineDays, by: { calendar.startOfDay(for: $0.date) }).values.compactMap { HealthOverviewAnalysis.median($0.map(\.value)) }
        add(.hrv, domain: .fitness, detail: "与前一段至少 7 个日值的个人基线比较；没有基线只展示。") { value in
            guard baseline.count >= 7, let median = HealthOverviewAnalysis.median(baseline), median > 0 else { return nil }
            return 50 + (value / median - 1) * 100
        }
        add(.vo2, domain: .fitness, window: 30, detail: "近 30 天中位数，按实际年龄及参考分组对照心肺参考表。") { value in
            guard let actualAge, let reference = FitnessAge.estimate(vo2: value, age: actualAge, sex: sex) else { return nil }
            return 50 + (Double(actualAge) - reference.years) * 2
        }
        add(.bmi, domain: .fitness, window: 30, detail: "仅使用已有 BMI；与体脂率合成一项体型参考，避免重复权重。") { value in
            65 - max(0, 18.5 - value, value - 24.9) * 6
        }
        add(.bodyFat, domain: .fitness, window: 30, detail: "仅有年龄与参考分组时参与；偏低也不等于更好。") { value in
            guard let actualAge, (20...79).contains(actualAge), sex != .unspecified else { return nil }
            let limits = sex == .male ? 10.0...25.0 : 20.0...35.0
            return 65 - max(0, limits.lowerBound - value, value - limits.upperBound) * 2
        }
        for metric in [HealthMetric.height, .weight] {
            add(metric, domain: .fitness, window: 90, detail: "近 90 天最近一次身体测量；仅作背景，不拼造 BMI 或年龄分数。")
        }
        for metric in [HealthMetric.heart, .oxygen, .respiration, .systolic, .diastolic] {
            add(metric, domain: .fitness, detail: "保留系统已有记录作背景展示；没有可靠的年龄换算依据，不计分。")
        }

        func score(_ id: String) -> Double? { factors.first { $0.id == id }?.score }
        func mean(_ values: [Double?]) -> Double? {
            let valid = values.compactMap { $0 }; return valid.isEmpty ? nil : valid.reduce(0, +) / Double(valid.count)
        }
        let activity = mean([score("exercise") ?? score("training") ?? score("steps"), score("strength")])
        let domainScores: [BodyAgeDomain: Double] = Dictionary(uniqueKeysWithValues: [
            (BodyAgeDomain.recovery, mean([score("sleep"), score("regularity")])),
            (.activity, activity),
            (.fitness, mean([score("restingHeart"), score("hrv"), score("vo2"), mean([score("bmi"), score("bodyFat")])]))
        ].compactMap { domain, value in value.map { (domain, $0) } })
        // Explain redundant factors as context, even though their raw values remain visible.
        for id in ["steps", "training"] where score("exercise") != nil || (id == "steps" && score("training") != nil) {
            if let index = factors.firstIndex(where: { $0.id == id }) { factors[index].score = nil; factors[index].detail += " 已采用更直接的运动记录，本项仅展示。" }
        }
        let contributing = factors.filter { $0.score != nil }
        var estimate: ExploratoryAgeEstimate?
        if let actualAge, (18...100).contains(actualAge), contributing.count >= 2, let score = mean(domainScores.values.map { Optional($0) }) {
            let adjustment = min(3, max(-3, Int(((50 - score) / 10).rounded())))
            let signals = contributing.map { ExploratoryAgeSignal(id: $0.id, title: $0.title, value: $0.value!, unit: $0.unit, score: $0.score!) }
            estimate = .init(age: max(18, actualAge + adjustment), actualAge: actualAge, score: score,
                             date: contributing.compactMap(\.date).max().map { calendar.startOfDay(for: $0) } ?? cutoff, signals: signals)
        }
        var trend: [BodyAgePoint] = []
        if includeTrend {
            for offset in (0..<30).reversed() {
                let end = calendar.date(byAdding: .day, value: -offset, to: cutoff)!
                if let value = report(input, actualAge: actualAge, sex: sex, workouts: workouts, sleep: sleep,
                                      now: end, calendar: calendar, includeTrend: false).estimate {
                    // Do not repeat a stale estimate as a newly observed daily point.
                    let date = calendar.date(byAdding: .day, value: -1, to: end)!
                    if value.date == date { trend.append(.init(date: date, age: value.age)) }
                }
            }
        }
        return .init(estimate: estimate, factors: factors, trend: trend, domainScores: domainScores)
    }

    private static func asleepSeconds(_ payload: SleepPayload) -> Double {
        payload.segments.filter { $0.stage.isAsleep }.reduce(0) { $0 + max(0, $1.end.timeIntervalSince($1.start)) }
    }
    private static func clockDeviation(_ hours: [Double]) -> Double {
        let angles = hours.map { $0 / 24 * 2 * Double.pi }
        let center = atan2(angles.map(sin).reduce(0, +), angles.map(cos).reduce(0, +))
        return sqrt(angles.map { angle in pow(atan2(sin(angle - center), cos(angle - center)) * 24 / (2 * Double.pi), 2) }.reduce(0, +) / Double(angles.count))
    }
}
