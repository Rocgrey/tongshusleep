import Foundation

/// Display-only examples never enter SwiftData, advice, account statistics or uploads.
enum NightlySleepPolicy {
    static func showsExample(source: SleepDashboardSource, records: [SleepRecord]) -> Bool {
        source != .health && !records.contains { source.includes($0) && $0.source != .sample }
    }

    static func isBedtime(now: Date, bedtimeMinute: Int, wakeMinute: Int, calendar: Calendar = .current) -> Bool {
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let start = ((bedtimeMinute - 90) % 1440 + 1440) % 1440
        return start < wakeMinute ? (start..<wakeMinute).contains(minute) : minute >= start || minute < wakeMinute
    }

    static func clock(_ minute: Int) -> String {
        let value = ((minute % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", value / 60, value % 60)
    }

    /// One recent source only; a new device observation without stages is not a sleep result.
    static func latestMeasured(_ records: [SleepRecord], now: Date) -> SleepRecord? {
        records.filter {
            $0.source != .sample && $0.source != .phone && $0.isVisible && $0.hasSleepDuration && $0.end <= now
        }.max { $0.end < $1.end }
    }

    static func advice(records: [SleepRecord], assessment: PSQIEntry?, goal: Double, now: Date = .now) -> NightlyAdvice {
        if let latest = latestMeasured(records, now: now), now.timeIntervalSince(latest.end) <= 7 * 86400,
           goal.isFinite, (4...12).contains(goal), Double(latest.asleepMinutes) < goal * 60 {
            return NightlyAdvice(practice: .breathing, title: "今晚，慢慢放松下来",
                reason: "\(latest.day.formatted(date: .abbreviated, time: .omitted))的\(latest.source.label)中，睡眠时长为\(SleepRecord.durationText(latest.asleepMinutes))，短于你设置的\(goal.formatted())小时目标。这只是一次记录与个人目标的比较，不代表睡眠质量评分，也不能据此判断压力或原因。")
        }
        if let assessment, assessment.date <= now, now.timeIntervalSince(assessment.date) <= 45 * 86400 {
            let practice = GrovePractice.recommended(for: assessment.result)
            return NightlyAdvice(practice: practice, title: "把今晚，留给好好休息",
                reason: "参考\(assessment.date.formatted(date: .abbreviated, time: .omitted))的睡眠自测。" + practice.note + " PSQI回顾近一个月，不是今晚的测量或每日压力评分。")
        }
        return NightlyAdvice(practice: .breathing, title: "今晚，从一次深呼吸开始",
            reason: "这是通用的睡前放松建议，没有根据示例图、缺失记录或设备连接状态判断你的睡眠。量力而行，不适时恢复自然呼吸。")
    }
}

struct NightlyAdvice {
    let practice: GrovePractice
    let title: String
    let reason: String
}
