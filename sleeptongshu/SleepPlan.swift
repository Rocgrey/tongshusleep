import Foundation
import Combine
import CryptoKit

/// A user-confirmed habit ledger, separate from measured sleep and health uploads.
struct SleepCheckIn: Codable, Equatable, Identifiable {
    let date: Date
    let day: String
    var id: String { day }
}

struct SleepPlanLedger: Codable, Equatable {
    let version: Int
    let id: UUID
    let timeZoneID: String
    var checkIns: [SleepCheckIn]

    init(timeZone: TimeZone) {
        version = 1; id = UUID(); timeZoneID = timeZone.identifier; checkIns = []
    }
    var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: timeZoneID) ?? .gmt
        return value
    }
    func dayKey(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    func dayDistance(_ start: Date, _ end: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: end)).day ?? 0
    }
    func validate() throws {
        guard version == 1, TimeZone(identifier: timeZoneID) != nil, checkIns.count <= 10_000 else { throw SleepPlanError.invalidHistory }
        var previous: SleepCheckIn?
        for item in checkIns {
            guard item.date.timeIntervalSince1970.isFinite, item.day == dayKey(item.date),
                  previous.map({ dayDistance($0.date, item.date) > 0 }) ?? true else { throw SleepPlanError.invalidHistory }
            previous = item
        }
    }
}

struct SleepPlanProgress {
    let ledger: SleepPlanLedger
    let now: Date
    let run: [SleepCheckIn]
    let earnedMilestones: Set<Int>
    let completedAt: Date?
    init(ledger: SleepPlanLedger, now: Date) {
        self.ledger = ledger; self.now = now
        var current: [SleepCheckIn] = [], earned = Set<Int>(), completion: Date?
        for item in ledger.checkIns {
            if let previous = current.last, ledger.dayDistance(previous.date, item.date) != 1 { current = [] }
            current.append(item)
            for milestone in [7, 14, 21] where current.count >= milestone { earned.insert(milestone) }
            if current.count == 21 { completion = item.date; break }
        }
        if completion == nil, let last = current.last, ledger.dayDistance(last.date, now) > 1 { current = [] }
        run = current; earnedMilestones = earned; completedAt = completion
    }
    var days: Int { min(21, run.count) }
    var stars: Int { ledger.checkIns.count * 10 }
    var checkedToday: Bool { ledger.checkIns.last?.day == ledger.dayKey(now) }
    var clockMovedBack: Bool { ledger.checkIns.last.map { ledger.dayDistance($0.date, now) < 0 } ?? false }
    var needsRestart: Bool { completedAt == nil && !ledger.checkIns.isEmpty && run.isEmpty }
    var isComplete: Bool { completedAt != nil }
    var canCheckIn: Bool { !checkedToday && !isComplete && !clockMovedBack }
}

enum SleepPlanError: LocalizedError {
    case invalidHistory, notReady, clockMovedBack
    var errorDescription: String? {
        switch self {
        case .invalidHistory: "本机打卡记录暂时无法读取，原文件已保留。请稍后重试。"
        case .notReady: "请登录后重新进入打卡计划。"
        case .clockMovedBack: "当前日期早于上次打卡，请检查手机日期与时间。"
        }
    }
}

@MainActor final class SleepPlanStore: ObservableObject {
    enum Result: Equatable { case checkedIn(restarted: Bool), alreadyCheckedIn, completed }
    @Published private(set) var ledger: SleepPlanLedger?
    @Published private(set) var now = Date.now
    @Published private(set) var message: String?
    @Published private(set) var isReady = false
    @Published private(set) var progress: SleepPlanProgress?
    private let directory: URL
    private var scope: String?
    private var file: URL? { scope.map { directory.appendingPathComponent($0 + ".json") } }

    init(directory: URL = .applicationSupportDirectory.appendingPathComponent("SleepPlan")) { self.directory = directory }
    static func appStore() -> SleepPlanStore {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing") {
            let args = ProcessInfo.processInfo.arguments
            let index = args.firstIndex(of: "-ui-testing-journey-store")
            let testID = index.flatMap { args.indices.contains($0 + 1) ? UUID(uuidString: args[$0 + 1]) : nil } ?? UUID()
            return SleepPlanStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("SleepPlan-UI-" + testID.uuidString))
        }
        #endif
        return SleepPlanStore()
    }
    /// Clear the previous account synchronously. No phone/email or raw service URL in filenames.
    func load(service: String, userID: Int?, at date: Date = .now) {
        scope = nil; ledger = nil; progress = nil; message = nil; isReady = false; now = date
        guard let userID else { return }
        scope = SHA256.hash(data: Data("\(service)|\(userID)".utf8)).map { String(format: "%02x", $0) }.joined()
        guard let file else { return }
        do {
            if FileManager.default.fileExists(atPath: file.path) {
                let stored = try JSONDecoder().decode(SleepPlanLedger.self, from: Data(contentsOf: file))
                try stored.validate(); ledger = stored
            } else {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-ui-testing"), ProcessInfo.processInfo.arguments.contains("-ui-testing-journey-20") || ProcessInfo.processInfo.arguments.contains("-ui-testing-journey-21") {
                var fixture = SleepPlanLedger(timeZone: .current)
                let completed = ProcessInfo.processInfo.arguments.contains("-ui-testing-journey-21")
                for offset in (-20)...(completed ? 0 : -1) {
                    let day = fixture.calendar.date(byAdding: .day, value: offset, to: date)!
                    fixture.checkIns.append(.init(date: day, day: fixture.dayKey(day)))
                }
                try persist(fixture); ledger = fixture
                }
                #endif
            }
            isReady = true; refresh(at: date)
        } catch { message = SleepPlanError.invalidHistory.localizedDescription }
    }
    func refresh(at date: Date = .now) {
        now = date
        progress = ledger.map { SleepPlanProgress(ledger: $0, now: date) }
    }
    func nextDayBoundary(after date: Date) -> Date {
        let calendar = ledger?.calendar ?? Calendar.current
        return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date.addingTimeInterval(86400)
    }
    @discardableResult func checkIn(at date: Date = .now, timeZone: TimeZone = .current) throws -> Result {
        refresh(at: date)
        guard isReady, scope != nil else { throw SleepPlanError.notReady }
        var next = ledger ?? SleepPlanLedger(timeZone: timeZone)
        let previous = SleepPlanProgress(ledger: next, now: date)
        if previous.isComplete { return .completed }
        if previous.checkedToday { return .alreadyCheckedIn }
        guard !previous.clockMovedBack else { throw SleepPlanError.clockMovedBack }
        next.checkIns.append(.init(date: date, day: next.dayKey(date)))
        try next.validate()
        // Publish and award stars only after the protected atomic write succeeds.
        try persist(next); ledger = next; refresh(at: date)
        return .checkedIn(restarted: previous.needsRestart)
    }
    private func persist(_ value: SleepPlanLedger) throws {
        guard let file else { throw SleepPlanError.notReady }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    static let contactURL = URL(string: "https://sleep.tongshugene.net/#contact")!
    var completionNote: String? {
        guard let progress, progress.isComplete else { return nil }
        return "Sleep Canopy · 连续21天好睡眠打卡\n计划编号：\(progress.ledger.id.uuidString)\n计日时区：\(progress.ledger.timeZoneID)\n打卡日期：\(progress.run.map(\.day).joined(separator: "、"))\n本机打卡记录，请由客服核实领取事项。"
    }
}
