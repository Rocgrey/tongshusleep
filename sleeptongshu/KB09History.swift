import Foundation

/// The SDK returns status changes in Unix seconds, not equal-length sleep epochs.
struct KB09History {
    struct Night {
        let start: Double
        let end: Double
        let points: [(time: Double, status: Int)]
    }

    var nights: [Night] = []
    var readings: [(time: Double, kind: VitalKind, value: Double)] = []
    var activities: [(time: Double, count: UInt)] = []
    var issues: [String] = []

    mutating func addLegacy(milliseconds: Int, stress: Int, oxygen: Int) {
        let time = Double(milliseconds) / 1000
        // The legacy fatigue field is reserved; only HwHrv carries HRV.
        if stress > 0 { readings.append((time, .stress, Double(stress))) }
        if oxygen > 0 { readings.append((time, .oxygen, Double(oxygen))) }
    }

    struct Batch {
        let sleep: [SleepPayload]
        let vitals: [WearableVital]
        let days: [DeviceStepDay]
        var issues: [String]

        var summary: String {
            var parts: [String] = []
            if !sleep.isEmpty { parts.append("睡眠 \(sleep.count) 段") }
            if !days.isEmpty { parts.append("步数 \(days.count) 天") }
            let counts = Dictionary(grouping: vitals, by: \.kind)
            for kind in VitalKind.allCases {
                if let rows = counts[kind] { parts.append("\(kind.title) \(rows.count) 条") }
            }
            var text = parts.isEmpty ? "KB09 暂未返回可用记录" : "已同步 " + parts.joined(separator: " · ")
            if !issues.isEmpty { text += "\n未完成：" + issues.joined(separator: "、") }
            return text
        }
    }

    func decode(deviceID: UUID, name: String, now: Date = .now) -> Batch {
        let key = WearableVital.deviceKey(deviceID.uuidString)
        let label = name + " · " + key.prefix(6)
        let lower = StepDates.calendar.startOfDay(for: now).addingTimeInterval(-6 * 86400).timeIntervalSince1970
        let range = lower...now.timeIntervalSince1970
        var samples: [String: WearableVital] = [:]
        var conflicts: Set<String> = []
        for row in readings where range.contains(row.time) && row.kind.isVisible && row.kind.accepts(row.value) {
            let sample = WearableVital(device: key, deviceLabel: label, date: Date(timeIntervalSince1970: row.time),
                                       kind: row.kind, value: row.value, origin: "KB09 · 设备历史")
            if let prior = samples[sample.id], prior.value != sample.value { conflicts.insert(sample.id) }
            samples[sample.id] = sample
        }
        let vitals = samples.values.filter { !conflicts.contains($0.id) }.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
        var records: [UUID: SleepPayload] = [:]
        for night in nights where range.contains(night.end) && night.start >= lower - 86400 {
            guard let segments = Self.segments(night), let start = segments.first?.start, let end = segments.last?.end else { continue }
            let externalID = "kb09:\(key):\(Int(night.start))"
            let id = HealthSleepNormalizer.stableID(externalID)
            let record = SleepPayload(id: id, start: start, end: end, source: .band, segments: segments,
                                      heartSamples: [], note: "", metadata: SleepMetadata(externalSource: label, externalID: externalID))
            if (try? record.validate()) != nil { records[id] = record }
        }

        // Activity points are interval counts. Re-reading an interval must not add it twice.
        var intervals: [Double: Int] = [:]
        var invalidDays: Set<String> = []
        for row in activities where range.contains(row.time) {
            if row.count > 200_000 || intervals[row.time].map({ $0 != row.count }) == true {
                invalidDays.insert(StepDates.format(Date(timeIntervalSince1970: row.time)))
            } else { intervals[row.time] = Int(row.count) }
        }
        let grouped = Dictionary(grouping: intervals) { StepDates.format(Date(timeIntervalSince1970: $0.key)) }
        let days = grouped.compactMap { day, rows -> DeviceStepDay? in
            let steps = rows.reduce(0) { $0 + $1.value }
            guard !invalidDays.contains(day), steps <= 200_000 else { return nil }
            return DeviceStepDay(device: key, deviceName: label, day: day, steps: steps, readAt: now, dayBasis: "北京时间（UTC+8）")
        }.sorted { $0.day < $1.day }
        return Batch(sleep: records.values.sorted { $0.start < $1.start }, vitals: vitals, days: days, issues: issues)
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
