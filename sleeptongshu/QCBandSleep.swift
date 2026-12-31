import Foundation
import CoreFoundation
import SwiftData

enum QCBandSleep {
    #if DEBUG
    static var testConnection: String? {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-ui-testing") else { return nil }
        if args.contains("-ui-testing-hk50-connected") { return "HK50" }
        return args.contains("-ui-testing-hk90-connected") ? "HK90" : nil
    }
    #endif

    static func model(_ name: String?) -> String {
        let family = DevicePresentation.family(name)
        return family.isHKBand ? family.title : "手环"
    }

    static func vitalOrigin(for name: String) -> String { model(name) + " · 设备历史" }
    static let historyOrigins = Set(["HK90", "HK50"].map { vitalOrigin(for: $0) })

    static func stepDays(_ rows: [[String: Any]], deviceID: UUID, name: String,
                         timeZone: TimeZone = .current, now: Date = .now) -> [DeviceStepDay] {
        let key = WearableVital.deviceKey(deviceID.uuidString)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.calendar = calendar
        clock.timeZone = timeZone
        clock.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let today = calendar.startOfDay(for: now)
        guard let first = calendar.date(byAdding: .day, value: -6, to: today) else { return [] }
        var totals: [String: Int] = [:]
        for row in rows {
            guard let day = row["stepDay"] as? Date, day >= first, day <= now else { continue }
            let date = String(clock.string(from: day).prefix(10))
            if let total = row["total"] as? Int, (0...200_000).contains(total), calendar.isDate(day, inSameDayAs: today) {
                totals[date] = max(totals[date] ?? 0, total)
            } else if let parts = row["intervals"] as? [String: Int], !parts.isEmpty, parts.count <= 1440 {
                guard parts.allSatisfy({ stamp, count in
                    guard (0...200_000).contains(count), let time = clock.date(from: stamp),
                          clock.string(from: time) == stamp, calendar.isDate(time, inSameDayAs: day) else { return false }
                    return time <= now || count == 0
                }) else { continue }
                let sum = parts.values.reduce(0, +)
                guard sum <= 200_000 else { continue }
                totals[date] = max(totals[date] ?? 0, sum)
            }
        }
        return totals.keys.sorted().compactMap { date in
            guard let count = totals[date] else { return nil }
            return DeviceStepDay(device: key, deviceName: name + " · " + key.prefix(6), day: date,
                                 steps: count, readAt: now, dayBasis: "手环日期")
        }
    }

    static func latestReadings(_ samples: [WearableVital], device: String?, now: Date = .now) -> [WearableVital] {
        guard let device else { return [] }
        return [VitalKind.heart, .oxygen, .stress, .hrv].compactMap { kind in
            samples.lazy.filter {
                $0.device == device && $0.kind == kind && $0.date <= now && accepts(kind, $0.value)
            }.max { $0.date < $1.date }
        }
    }

    // The QCBand SDK uses 0 for an empty slot, including the lowest pressure band.
    static let pressureBands: [(label: String, range: ClosedRange<Int>)] = [
        ("放松", 0...29), ("正常", 30...59), ("中", 60...79), ("高", 80...100)
    ]

    static func pressureBand(_ value: Double) -> Int? {
        guard (1...100).contains(value), value == value.rounded() else { return nil }
        return pressureBands.firstIndex { $0.range.contains(Int(value)) }
    }

    static func accepts(_ kind: VitalKind, _ value: Double) -> Bool {
        kind == .stress ? pressureBand(value) != nil : kind.accepts(value)
    }

    static func decodeVitals(_ rows: [[String: Any]], deviceID: UUID, name: String,
                             calendar: Calendar = .current, now: Date = .now) -> [WearableVital] {
        let key = WearableVital.deviceKey(deviceID.uuidString)
        let label = name + " · " + key.prefix(6)
        let earliest = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) ?? now
        let origin = vitalOrigin(for: name)
        var samples: [String: WearableVital] = [:]
        var conflicts: Set<String> = []
        var primaryPressure = Set<Date>()
        for row in rows {
            guard let raw = row["kind"] as? String,
                  let kind = raw == "timedStress" ? VitalKind.stress : VitalKind(rawValue: raw),
                  metricKinds.contains(kind),
                  let date = row["date"] as? Date, date >= earliest, date <= now,
                  let number = row["value"] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { continue }
            let value = number.doubleValue
            guard accepts(kind, value) else { continue }
            let sample = WearableVital(device: key, deviceLabel: label, date: date, kind: kind, value: value, origin: origin)
            // Prefer the SDK's absolute timestamp over the interval grid at the same instant.
            if kind == .stress {
                if raw == "timedStress" {
                    if primaryPressure.contains(date) { continue }
                } else if primaryPressure.insert(date).inserted {
                    conflicts.remove(sample.id)
                    samples[sample.id] = sample
                    continue
                }
            }
            if let prior = samples[sample.id], prior.value != value { conflicts.insert(sample.id) }
            samples[sample.id] = sample
        }
        return samples.values.filter { !conflicts.contains($0.id) }.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
    }

    static let metricKinds: [VitalKind] = [.heart, .oxygen, .hrv, .stress, .temperature]

    static func nightSignals(record: SleepRecord, samples: [WearableVital]) -> BIONightPresentation? {
        guard record.source == .band, let key = deviceKey(record.metadata?.externalID) else { return nil }
        let isQCBand = record.metadata?.externalID?.hasPrefix("qcband:") == true
        let matching = samples.filter {
            $0.device == key && $0.date >= record.start && $0.date < record.end && $0.kind.accepts($0.value)
                && (!isQCBand || (metricKinds.contains($0.kind) && accepts($0.kind, $0.value)))
        }
        return BIONightPresentation(samples: matching, segments: record.segments)
    }

    static func deviceKey(_ externalID: String?) -> String? {
        guard let parts = externalID?.split(separator: ":"), parts.count == 3,
              ["qcband", "kb09", "kb06"].contains(parts[0]), parts[1].utf8.count == 64,
              parts[1].utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        return String(parts[1])
    }

    @MainActor static func save(_ records: [SleepPayload], in context: ModelContext) throws {
        do {
            for incoming in records {
                let id = incoming.id
                var query = FetchDescriptor<SleepRecord>(predicate: #Predicate { $0.id == id })
                query.fetchLimit = 1
                if let existing = try context.fetch(query).first {
                    guard existing.source == .band, existing.metadata?.externalID == incoming.metadata?.externalID else { continue }
                    var updated = incoming
                    updated.note = existing.note
                    existing.replace(with: updated)
                } else {
                    context.insert(SleepRecord(incoming))
                }
            }
            if context.hasChanges { try context.save() }
        } catch {
            context.rollback()
            throw error
        }
    }

    enum ReadError: LocalizedError {
        case transfer(String), emptyHistory, invalidHistory

        var errorDescription: String? {
            switch self {
            case .transfer(let message): message
            case .emptyHistory: "手环最近 7 天没有返回主睡眠。请确认在 QRing 中能看到日期对应的夜间睡眠。"
            case .invalidHistory: "手环已返回历史，但没有通过时间或睡眠分期校验的记录，未保存。"
            }
        }
    }

    static func importResult(_ nights: [[[String: Any]]], deviceID: UUID, name: String,
                             timeZone: TimeZone = .current, now: Date = .now) -> Result<[SleepPayload], ReadError> {
        guard !nights.isEmpty else { return .failure(.emptyHistory) }
        let records = decode(nights, deviceID: deviceID, name: name, timeZone: timeZone, now: now)
        return records.isEmpty ? .failure(.invalidHistory) : .success(records)
    }

    private static func stageClock(_ timeZone: TimeZone) -> DateFormatter {
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.calendar = Calendar(identifier: .gregorian)
        clock.timeZone = timeZone
        clock.dateFormat = "yyyy-MM-dd HH:mm:ss"
        clock.isLenient = false
        return clock
    }

    private static func segment(_ row: [String: Any], clock: DateFormatter, now: Date) -> SleepSegment? {
        guard let from = row["start"] as? String, let to = row["end"] as? String,
              let type = row["type"] as? Int, let start = clock.date(from: from),
              let end = clock.date(from: to), clock.string(from: start) == from, clock.string(from: end) == to,
              start < end, end <= now else { return nil }
        let stage: SleepStage = switch type {
        case 1: .awake
        case 2: .light
        case 3: .deep
        case 4: .rem
        default: .unobserved
        }
        return SleepSegment(stage: stage, start: start, end: end)
    }

    static func playbackSegments(_ nights: [[[String: Any]]], now: Date) -> [SleepSegment]? {
        let clock = stageClock(.current)
        var result: [SleepSegment] = []
        for night in nights {
            guard !night.isEmpty, night.count <= 1440 else { return nil }
            for row in night {
                guard let item = segment(row, clock: clock, now: now) else { return nil }
                result.append(item)
            }
        }
        return result
    }

    static func decode(_ nights: [[[String: Any]]], deviceID: UUID, name: String,
                       timeZone: TimeZone = .current, now: Date = .now) -> [SleepPayload] {
        let clock = stageClock(timeZone)
        var results: [UUID: SleepPayload] = [:]
        for night in nights.prefix(14) where !night.isEmpty && night.count <= 1440 {
            let intervals = night.compactMap { segment($0, clock: clock, now: now) }.sorted { $0.start < $1.start }
            guard intervals.count == night.count, let start = intervals.first?.start,
                  let end = intervals.last?.end, end.timeIntervalSince(start) <= 86400,
                  intervals.contains(where: { $0.stage.isAsleep }) else { continue }
            var segments: [SleepSegment] = []
            var cursor = start
            var overlaps = false
            for segment in intervals {
                if cursor > segment.start { overlaps = true; break }
                if cursor < segment.start { segments.append(.init(stage: .unobserved, start: cursor, end: segment.start)) }
                segments.append(segment)
                cursor = segment.end
            }
            guard !overlaps else { continue }
            // Full-day history precedes V2. Do not import overlapping copies of one night.
            guard !results.values.contains(where: { $0.start < end && start < $0.end }) else { continue }
            let deviceKey = WearableVital.deviceKey(deviceID.uuidString)
            let externalID = "qcband:\(deviceKey):\(Int(start.timeIntervalSince1970))"
            let id = HealthSleepNormalizer.stableID(externalID)
            let payload = SleepPayload(id: id, start: start, end: end, source: .band, segments: segments,
                heartSamples: [], note: "", metadata: SleepMetadata(externalSource: name + " · " + deviceKey.prefix(6), externalID: externalID))
            if (try? payload.validate()) != nil { results[id] = payload }
        }
        return results.values.sorted { $0.start < $1.start }
    }
}
