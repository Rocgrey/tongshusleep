import Foundation

enum KBMonitor: String, CaseIterable {
    case heart = "心率", oxygen = "血氧", stress = "压力", hrv = "HRV"

    var kind: VitalKind {
        switch self {
        case .heart: .heart
        case .oxygen: .oxygen
        case .stress: .stress
        case .hrv: .hrv
        }
    }

    struct Setting: Equatable {
        let enabled: Bool
        var minutes: Int? = nil

        var intervalText: String {
            guard enabled else { return "已关闭" }
            if let minutes, minutes > 0 { return "每 \(minutes) 分钟" }
            return "手环控制"
        }

        func waiting(last: Date?, since: Date?, now: Date) -> Bool {
            guard enabled else { return false }
            guard let last, last >= (since ?? .distantPast) else { return true }
            if let minutes, minutes > 0 {
                return now.timeIntervalSince(last) >= Double(minutes) * 120
            }
            return !StepDates.calendar.isDate(last, inSameDayAs: now)
        }
    }

    static func latestSamples(_ samples: [WearableVital], device: String, now: Date = .now) -> [VitalKind: Date] {
        // KB06 can return a manual result again in history, rounded to whole seconds.
        var manual: [VitalKind: Set<TimeInterval>] = [:]
        for sample in samples where sample.device == device && sample.origin == "KB06 · 佩戴测量" {
            manual[sample.kind, default: []].insert(floor(sample.date.timeIntervalSince1970))
        }
        var latest: [VitalKind: Date] = [:]
        for sample in samples where sample.device == device && sample.date <= now &&
            (sample.origin == "KB06 · 设备历史" || sample.origin == "KB06 · 实时回传（手机接收时间）") &&
            sample.kind.accepts(sample.value) {
            guard manual[sample.kind]?.contains(floor(sample.date.timeIntervalSince1970)) != true else { continue }
            latest[sample.kind] = max(latest[sample.kind] ?? .distantPast, sample.date)
        }
        return latest
    }
}

struct KB06PollSchedule {
    static let interval: TimeInterval = 300
    private(set) var due: Date?

    mutating func reset(from now: Date) {
        due = now.addingTimeInterval(Self.interval)
    }

    func delay(now: Date, active: Bool, ready: Bool, busy: Bool) -> TimeInterval? {
        guard active, ready, let due else { return nil }
        return max(busy ? 10 : 0, due.timeIntervalSince(now))
    }
}

struct KB06Measurement {
    let kind: VitalKind
    let start: Date
    private(set) var result: (date: Date, value: Double)?

    init(kind: VitalKind, start: Date = .now) {
        self.kind = kind
        self.start = start
    }

    mutating func receive(value: Double, timestamp: Double, now: Date = .now) {
        let time = timestamp == 0 ? now.timeIntervalSince1970 : KB09History.seconds(timestamp)
        guard time >= floor(start.timeIntervalSince1970), time <= now.timeIntervalSince1970,
              time >= (result?.date.timeIntervalSince1970 ?? 0) else { return }
        switch kind {
        case .heart where (30...220).contains(value), .oxygen where (50...100).contains(value):
            result = (Date(timeIntervalSince1970: time), value)
        default: break
        }
    }
}

/// The SDK returns timestamped status changes, not equal-length sleep epochs.
struct KB09History {
    struct Night {
        let start: Double
        let end: Double
        let points: [(time: Double, status: Int)]
    }

    var nights: [Night] = []
    typealias Reading = (time: Double, kind: VitalKind, value: Double)
    var readings: [Reading] = []
    var supplemental: [Reading] = []
    var restingHeart: [(time: Double, value: Double)] = []
    var skinTemperatures: [(time: Double, value: Double)] = []
    var activities: [(time: Double, count: UInt)] = []
    var issues: [String] = []
    var receivedSleepPoints = false
    var clockMismatch = false
    var disabled: [String] = []
    var monitors: [KBMonitor: KBMonitor.Setting] = [:]

    mutating func addLegacy(milliseconds: Int, stress: Int, oxygen: Int) {
        let time = Self.seconds(Double(milliseconds))
        // The legacy fatigue field is reserved; only HwHrv carries HRV.
        if stress > 0 { supplemental.append((time, .stress, Double(stress))) }
        if oxygen > 0 { supplemental.append((time, .oxygen, Double(oxygen))) }
    }

    struct Batch {
        let sleep: [SleepPayload]
        let vitals: [WearableVital]
        let days: [DeviceStepDay]
        let issues: [String]
        let notes: [String]

        var summary: String {
            var parts: [String] = []
            if !sleep.isEmpty { parts.append("睡眠 \(sleep.count) 段") }
            if !days.isEmpty { parts.append("步数 \(days.count) 天") }
            let counts = Dictionary(grouping: vitals.filter { !$0.isRestingHeart }, by: \.kind)
            let resting = vitals.filter(\.isRestingHeart).count
            if resting > 0 { parts.append("静息心率 \(resting) 条") }
            for kind in VitalKind.allCases {
                if let rows = counts[kind], let first = rows.first { parts.append("\(first.metricTitle) \(rows.count) 条") }
            }
            var lines = parts.isEmpty ? [] : ["已同步 " + parts.joined(separator: " · ")]
            lines += notes
            if !issues.isEmpty { lines.append("未完成：" + issues.joined(separator: "、")) }
            return lines.joined(separator: "\n")
        }
    }

    // KB06 protocol 101 returns milliseconds for some histories despite the seconds specification.
    static func seconds(_ timestamp: Double) -> Double {
        timestamp >= 1_000_000_000_000 ? timestamp / 1000 : timestamp
    }

    static func historyWindow(now: Date) -> ClosedRange<Double> {
        let lower = StepDates.calendar.startOfDay(for: now).addingTimeInterval(-6 * 86400)
        return lower.timeIntervalSince1970...now.timeIntervalSince1970
    }

    func decode(deviceID: UUID, name: String, now: Date = .now) -> Batch {
        let key = WearableVital.deviceKey(deviceID.uuidString)
        let model = DevicePresentation.family(name).title
        let label = name + " · " + key.prefix(6)
        let range = Self.historyWindow(now: now)
        let sleepDays = model == "KB06" ? 30 : 7
        let lower = range.lowerBound - Double(sleepDays - 7) * 86400
        let sleepRange = lower...range.upperBound
        var samples: [String: WearableVital] = [:]
        var conflicts: Set<String> = []
        var primaryIDs: Set<String> = []
        func add(_ timestamp: Double, _ kind: VitalKind, _ value: Double, skin: Bool = false, fallback: Bool = false, resting: Bool = false) {
            let time = Self.seconds(timestamp)
            let window = kind == .heart || kind == .oxygen ? sleepRange : range
            guard window.contains(time), kind.isVisible, kind.accepts(value) else { return }
            let sample = WearableVital(device: key, deviceLabel: label, date: Date(timeIntervalSince1970: time),
                                       kind: kind, value: value, origin: model + (skin ? " · 皮肤温度" : resting ? " · 静息心率" : " · 设备历史"))
            // Only fill gaps in the dedicated history. Conflicts within one source remain excluded.
            if fallback && primaryIDs.contains(sample.id) { return }
            if !fallback { primaryIDs.insert(sample.id) }
            if let prior = samples[sample.id], prior.value != sample.value { conflicts.insert(sample.id) }
            samples[sample.id] = sample
        }
        for row in readings { add(row.time, row.kind, row.value) }
        for row in skinTemperatures { add(row.time, .temperature, row.value, skin: true) }
        for row in supplemental { add(row.time, row.kind, row.value, fallback: true) }
        let regular = Set(samples.values.filter { $0.kind == .heart }.map { floor($0.date.timeIntervalSince1970) })
        for row in restingHeart where !regular.contains(floor(Self.seconds(row.time))) {
            add(row.time, .heart, row.value, resting: true)
        }
        let vitals = samples.values.filter { !conflicts.contains($0.id) }.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
        var records: [UUID: SleepPayload] = [:]
        for raw in nights where sleepRange.contains(Self.seconds(raw.end)) && Self.seconds(raw.start) >= lower - 86400 {
            let night = Night(start: Self.seconds(raw.start), end: Self.seconds(raw.end),
                              points: raw.points.map { (Self.seconds($0.time), $0.status) })
            guard let segments = Self.segments(night), let start = segments.first?.start, let end = segments.last?.end else { continue }
            let externalID = "\(model.lowercased()):\(key):\(Int(night.start))"
            let id = HealthSleepNormalizer.stableID(externalID)
            let record = SleepPayload(id: id, start: start, end: end, source: .band, segments: segments,
                                      heartSamples: [], note: "", metadata: SleepMetadata(externalSource: label, externalID: externalID))
            if (try? record.validate()) != nil { records[id] = record }
        }

        // Activity points are interval counts. Re-reading an interval must not add it twice.
        var intervals: [Double: Int] = [:]
        var invalidDays: Set<String> = []
        for row in activities {
            let time = Self.seconds(row.time)
            guard range.contains(time) else { continue }
            if row.count > 200_000 || intervals[time].map({ $0 != row.count }) == true {
                invalidDays.insert(StepDates.format(Date(timeIntervalSince1970: time)))
            } else { intervals[time] = Int(row.count) }
        }
        let grouped = Dictionary(grouping: intervals) { StepDates.format(Date(timeIntervalSince1970: $0.key)) }
        let days = grouped.compactMap { day, rows -> DeviceStepDay? in
            let steps = rows.reduce(0) { $0 + $1.value }
            guard !invalidDays.contains(day), steps <= 200_000 else { return nil }
            return DeviceStepDay(device: key, deviceName: label, day: day, steps: steps, readAt: now, dayBasis: "北京时间（UTC+8）")
        }.sorted { $0.day < $1.day }
        var notes: [String] = []
        if records.isEmpty {
            if receivedSleepPoints || !nights.isEmpty {
                notes.append("收到睡眠数据，但近 \(sleepDays) 天没有时间和分期完整的记录")
            } else if !issues.contains(where: { $0.hasPrefix("睡眠") }) {
                notes.append(vitals.isEmpty && days.isEmpty && readings.isEmpty && supplemental.isEmpty && activities.isEmpty && issues.isEmpty
                    ? "已连接 \(model)，手环未返回历史记录"
                    : "手环未返回睡眠记录")
            }
        }
        if (!readings.isEmpty || !supplemental.isEmpty || !activities.isEmpty) && vitals.isEmpty && days.isEmpty {
            notes.append("收到的步数或体征超出同步范围或数值无效")
        }
        if clockMismatch { notes.append("手环与手机时间不一致，请检查手环时间") }
        if !disabled.isEmpty { notes.append("自动监测已关闭：" + disabled.joined(separator: "、")) }
        return Batch(sleep: records.values.sorted { $0.start < $1.start }, vitals: vitals, days: days, issues: issues, notes: notes)
    }

    private static func segments(_ night: Night) -> [SleepSegment]? {
        guard night.start < night.end, night.end - night.start <= 86400, night.points.count <= 8640,
              night.points.allSatisfy({ $0.time.isFinite }) else { return nil }
        var changes: [Double: SleepStage] = [night.start: .unobserved]
        for point in night.points where point.time >= night.start && point.time < night.end {
            let stage: SleepStage
            switch point.status {
            case 0: stage = .deep
            case 1: stage = .light
            case 2: stage = .awake
            case 5: stage = .rem
            default: stage = .unobserved
            }
            if let existing = changes[point.time], existing != .unobserved {
                if stage == .unobserved { continue }
                if stage != existing { return nil }
            }
            changes[point.time] = stage
        }
        let times = changes.keys.sorted() + [night.end]
        var segments: [SleepSegment] = []
        for (from, to) in zip(times, times.dropFirst()) {
            guard let stage = changes[from] else { continue }
            let end = Date(timeIntervalSince1970: to)
            if segments.last?.stage == stage {
                segments[segments.count - 1].end = end
            } else {
                segments.append(SleepSegment(stage: stage, start: Date(timeIntervalSince1970: from), end: end))
            }
        }
        return segments.contains { $0.stage.isAsleep } ? segments : nil
    }
}
