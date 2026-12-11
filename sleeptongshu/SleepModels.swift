import Foundation
import SwiftData

enum SleepDataSource: String, Codable, CaseIterable {
    case sample, manual, healthKit, band, phone
    var label: String {
        switch self {
        case .sample: "示例数据"
        case .manual: "手动记录"
        case .healthKit: "系统健康"
        case .band: "设备记录"
        case .phone: "手机估算"
        }
    }
}

enum SleepStage: String, Codable, CaseIterable, Identifiable {
    case awake, rem, light, deep, unspecified, unobserved, inBed
    var id: String { rawValue }
    var label: String {
        switch self { case .awake: "清醒"; case .rem: "快速眼动"; case .light: "浅睡"; case .deep: "深睡"; case .unspecified: "未分期睡眠"; case .unobserved: "未记录"; case .inBed: "卧床（睡眠未确定）" }
    }
    var level: Int {
        switch self { case .awake: 3; case .rem: 2; case .light: 1; case .deep: 0; case .unspecified: 4; case .unobserved: -1; case .inBed: -2 }
    }
    var isAsleep: Bool { [.light, .deep, .rem, .unspecified].contains(self) }
}

struct SleepSegment: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var stage: SleepStage
    var start: Date
    var end: Date
    var minutes: Int { max(0, Int(end.timeIntervalSince(start) / 60)) }
}

struct HeartSample: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var date: Date
    var bpm: Double
}

struct SleepPayload: Codable, Identifiable {
    var id: UUID
    var start: Date
    var end: Date
    var source: SleepDataSource
    var segments: [SleepSegment]
    var heartSamples: [HeartSample]
    var averageHeartRate: Double?
    var averageSpO2: Double?
    var averageRespiratoryRate: Double?
    var note: String
    var metadata: SleepMetadata? = nil

    func validate() throws {
        guard end > start, end.timeIntervalSince(start) <= 24 * 3600, note.count <= 2000 else { throw SleepDataError.invalidRecord }
        var previousEnd = start
        for segment in segments {
            guard segment.start >= previousEnd, segment.end > segment.start, segment.end <= end else { throw SleepDataError.invalidRecord }
            previousEnd = segment.end
        }
        // A staged record must cover the full observed interval, without gaps.
        if let first = segments.first, let last = segments.last {
            guard first.start == start, last.end == end,
                  zip(segments, segments.dropFirst()).allSatisfy({ $0.end == $1.start }) else { throw SleepDataError.invalidRecord }
        }
        if let value = averageHeartRate, !value.isFinite || !(20...250).contains(value) { throw SleepDataError.invalidRecord }
        if let value = averageSpO2, !value.isFinite || !(0...100).contains(value) { throw SleepDataError.invalidRecord }
        if let value = averageRespiratoryRate, !value.isFinite || !(1...80).contains(value) { throw SleepDataError.invalidRecord }
        guard heartSamples.allSatisfy({ $0.date >= start && $0.date <= end && $0.bpm.isFinite && (20...250).contains($0.bpm) }) else { throw SleepDataError.invalidRecord }
        if let phone = metadata?.phone {
            guard phone.epochs.count <= 1441, phone.epochs == phone.epochs.sorted(by: { $0.date < $1.date }),
                  Set(phone.epochs.map(\.date)).count == phone.epochs.count,
                  phone.epochs.allSatisfy({ $0.date >= start && $0.date < end && $0.isValid }),
                  phone.estimatedMinutes.map({ (0...inBedMinutes).contains($0) }) ?? true,
                  phone.estimatedOnset.map({ $0 >= start && $0 < end }) ?? true else { throw SleepDataError.invalidRecord }
        }
    }
    private var inBedMinutes: Int { Int(end.timeIntervalSince(start) / 60) }
}

enum SleepDataError: LocalizedError {
    case invalidRecord, unsupportedVersion, tooLarge
    var errorDescription: String? {
        switch self {
        case .invalidRecord: "记录的时间、阶段或体征不完整，请检查数据。"
        case .unsupportedVersion: "此备份版本暂不支持。"
        case .tooLarge: "备份过大，请选择 10 MB 以内的文件。"
        }
    }
}

/// Reference storage is deliberately unobserved: reading a chart must not publish
/// another model change. Compare the encoded field so every write/refresh invalidates it.
private final class SleepRecordDecodeCache {
    var segmentsData: Data?
    var segments: [SleepSegment] = []
    var heartData: Data?
    var hearts: [HeartSample] = []
    var metadataData: Data?
    var metadata: SleepMetadata?
    var nightMetadataData: Data?
    var nightSegmentsData: Data?
    var nightPresentation: BIONightPresentation?
    var clockZone: String?
    var clockFormatter: DateFormatter?
    var calendarLabel: String?
    var calendarZone: String?
    var calendarDay: Date?
}

@Model
final class SleepRecord {
    @Attribute(.unique) var id: UUID
    var start: Date
    var end: Date
    var sourceRawValue: String
    var segmentsData: Data
    var heartSamplesData: Data
    var averageHeartRate: Double?
    var averageSpO2: Double?
    var averageRespiratoryRate: Double?
    var note: String
    var metadataData: Data?
    @Transient private var decoded = SleepRecordDecodeCache()

    init(_ payload: SleepPayload) {
        id = payload.id
        start = payload.start
        end = payload.end
        sourceRawValue = payload.source.rawValue
        segmentsData = (try? JSONEncoder().encode(payload.segments)) ?? Data()
        heartSamplesData = (try? JSONEncoder().encode(payload.heartSamples)) ?? Data()
        averageHeartRate = payload.averageHeartRate
        averageSpO2 = payload.averageSpO2
        averageRespiratoryRate = payload.averageRespiratoryRate
        note = payload.note
        metadataData = payload.metadata.flatMap { try? JSONEncoder().encode($0) }
    }

    func replace(with payload: SleepPayload) {
        let savedAIS = metadata?.aisScore
        start = payload.start; end = payload.end; sourceRawValue = payload.source.rawValue
        segmentsData = (try? JSONEncoder().encode(payload.segments)) ?? Data()
        heartSamplesData = (try? JSONEncoder().encode(payload.heartSamples)) ?? Data()
        averageHeartRate = payload.averageHeartRate; averageSpO2 = payload.averageSpO2
        averageRespiratoryRate = payload.averageRespiratoryRate; note = payload.note
        var nextMetadata = payload.metadata
        if let savedAIS, nextMetadata?.aisScore == nil {
            if nextMetadata == nil { nextMetadata = SleepMetadata() }
            nextMetadata?.aisScore = savedAIS
        }
        metadataData = nextMetadata.flatMap { try? JSONEncoder().encode($0) }
    }

    var source: SleepDataSource { SleepDataSource(rawValue: sourceRawValue) ?? .manual }
    var seriesKey: String { metadata?.externalSource.map { "\(source.rawValue)|\($0)" } ?? source.rawValue }
    var seriesLabel: String { DevicePresentation.name(metadata?.externalSource ?? source.label) }
    var segments: [SleepSegment] {
        let data = segmentsData
        if decoded.segmentsData != data {
            decoded.segments = (try? JSONDecoder().decode([SleepSegment].self, from: data)) ?? []
            decoded.segmentsData = data
        }
        return decoded.segments
    }
    var heartSamples: [HeartSample] {
        let data = heartSamplesData
        if decoded.heartData != data {
            decoded.hearts = (try? JSONDecoder().decode([HeartSample].self, from: data)) ?? []
            decoded.heartData = data
        }
        return decoded.hearts
    }
    var metadata: SleepMetadata? {
        let data = metadataData
        if decoded.metadataData != data {
            decoded.metadata = data.flatMap { try? JSONDecoder().decode(SleepMetadata.self, from: $0) }
            decoded.metadataData = data
        }
        return decoded.metadata
    }
    var nightPresentation: BIONightPresentation {
        let metadataBytes = metadataData, segmentBytes = segmentsData
        if decoded.nightPresentation == nil || decoded.nightMetadataData != metadataBytes || decoded.nightSegmentsData != segmentBytes {
            decoded.nightPresentation = BIONightPresentation(samples: metadata?.bioNight?.samples ?? [], segments: segments)
            decoded.nightMetadataData = metadataBytes; decoded.nightSegmentsData = segmentBytes
        }
        return decoded.nightPresentation!
    }
    var isVisible: Bool { metadata?.healthSleep?.isRemoved != true }
    var onlyInBed: Bool { source == .healthKit && !hasSleepDuration && (segments.contains { $0.stage == .inBed } || metadata?.healthSleep?.samples.contains { $0.stage == .inBed } == true) }
    var hasCompleteCoverage: Bool { !segments.isEmpty && !segments.contains { [.unobserved, .inBed].contains($0.stage) } }
    var sleepOnset: Date? { source == .healthKit || metadata?.encryptedBand != nil || metadata?.bioNight != nil ? segments.first(where: { $0.stage.isAsleep })?.start : start }
    var sleepEnd: Date? { source == .healthKit || metadata?.encryptedBand != nil || metadata?.bioNight != nil ? segments.last(where: { $0.stage.isAsleep })?.end : end }
    var displayTimeZone: TimeZone {
        metadata?.healthSleep.flatMap { TimeZone(identifier: $0.timeZoneIdentifier) }
            ?? metadata?.encryptedBand.flatMap { TimeZone(secondsFromGMT: $0.utcOffsetMinutes * 60) }
            ?? metadata?.bioNight.flatMap { TimeZone(identifier: $0.timeZoneIdentifier) } ?? .current
    }
    func displayClock(_ date: Date) -> String {
        let zone = displayTimeZone
        if decoded.clockFormatter == nil || decoded.clockZone != zone.identifier {
            let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = Calendar(identifier: .gregorian); formatter.timeZone = zone; formatter.dateFormat = "HH:mm"
            decoded.clockFormatter = formatter; decoded.clockZone = zone.identifier
        }
        return decoded.clockFormatter!.string(from: date)
    }
    /// A calendar label, not elapsed time: keep the end date in the sample's original timezone.
    var day: Date {
        guard let label = metadata?.healthSleep?.endDay ?? metadata?.encryptedBand?.endDay ?? metadata?.bioNight?.endDay else { return Calendar.current.startOfDay(for: end) }
        let zone = TimeZone.current
        if decoded.calendarLabel == label, decoded.calendarZone == zone.identifier, let date = decoded.calendarDay { return date }
        let formatter = DateFormatter(); formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = zone; formatter.dateFormat = "yyyy-MM-dd"
        let parsed = formatter.date(from: label)
        decoded.calendarLabel = label; decoded.calendarZone = zone.identifier; decoded.calendarDay = parsed
        return parsed ?? Calendar.current.startOfDay(for: end)
    }
    var inBedMinutes: Int { max(0, Int(end.timeIntervalSince(start) / 60)) }
    var asleepMinutes: Int {
        if metadata?.bioNight != nil && segments.isEmpty { return 0 }
        if source == .phone { return metadata?.phone?.estimatedMinutes ?? 0 }
        if source == .healthKit { return Int(segments.filter { $0.stage.isAsleep }.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) } / 60) }
        return segments.isEmpty ? inBedMinutes : segments.filter { $0.stage.isAsleep }.map(\.minutes).reduce(0, +)
    }
    var hasStages: Bool { segments.contains { [.deep, .light, .rem].contains($0.stage) } }
    var hasSleepDuration: Bool {
        if metadata?.bioNight != nil { return segments.contains { $0.stage.isAsleep } }
        if source == .healthKit { return segments.contains { $0.stage.isAsleep } }
        return source != .phone || metadata?.phone?.estimatedMinutes != nil
    }
    func minutes(_ stage: SleepStage) -> Int { Int(segments.filter { $0.stage == stage }.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) } / 60) }
    var efficiency: Int? {
        guard hasCompleteCoverage, inBedMinutes > 0 else { return nil }
        if source == .healthKit {
            guard hasSleepDuration, let health = metadata?.healthSleep, health.bedRangeIsComplete != false,
                  HealthSleepNormalizer.covers(start...end, with: health.samples.filter { $0.stage == .inBed }) else { return nil }
        }
        return Int(Double(asleepMinutes) / Double(inBedMinutes) * 100)
    }
    func share(_ stage: SleepStage) -> Int? {
        if (source == .healthKit || metadata?.bioNight != nil) && !segments.contains(where: { $0.stage == stage }) { return nil }
        guard [.deep, .light, .rem].contains(stage), hasStages,
              !segments.contains(where: { [.unobserved, .unspecified, .inBed].contains($0.stage) }), asleepMinutes > 0 else { return nil }
        return Int(Double(minutes(stage)) / Double(asleepMinutes) * 100)
    }
    var deepShare: Int? { share(.deep) }
    var awakenings: Int? {
        if source == .healthKit || metadata?.encryptedBand != nil || metadata?.bioNight != nil {
            guard hasSleepDuration, hasCompleteCoverage, hasStages || segments.contains(where: { $0.stage == .awake }) else { return nil }
            return segments.indices.filter { index in
                index > 0 && segments[index].stage == .awake && segments[index - 1].stage.isAsleep && segments.dropFirst(index + 1).contains { $0.stage.isAsleep }
            }.count
        }
        return hasStages && hasCompleteCoverage ? segments.dropFirst().filter { $0.stage == .awake }.count : nil
    }
    var awakeMinutes: Int? {
        if (source == .healthKit || metadata?.encryptedBand != nil || metadata?.bioNight != nil) && (!hasCompleteCoverage || (!hasStages && !segments.contains { $0.stage == .awake })) { return nil }
        return hasSleepDuration && !segments.isEmpty ? minutes(.awake) : nil
    }
    var score: Int? {
        guard source != .healthKit, metadata?.encryptedBand == nil, metadata?.bioNight == nil else { return nil }
        guard let efficiency else { return nil }
        let duration = min(100, Int(Double(asleepMinutes) / 480 * 100))
        return Int((Double(duration) * 0.6 + Double(efficiency) * 0.4).rounded())
    }
    var payload: SleepPayload {
        SleepPayload(id: id, start: start, end: end, source: source, segments: segments, heartSamples: heartSamples,
                     averageHeartRate: averageHeartRate, averageSpO2: averageSpO2,
                     averageRespiratoryRate: averageRespiratoryRate, note: note, metadata: metadata)
    }
    static func durationText(_ minutes: Int) -> String { "\(minutes / 60)小时\(minutes % 60)分" }
    static func clock(_ date: Date) -> String { date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)) }
}

/// Inputs are one selected source series; nights and naps share the sleep end-date label.
struct SleepTrendWindow {
    let dates: [Date]
    let start: Date
    let end: Date
    init(days: Int, now: Date = .now, calendar: Calendar = .current) {
        let count = max(1, days)
        let today = calendar.startOfDay(for: now)
        dates = (0..<count).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        start = dates.first ?? today
        end = calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86400)
    }
    var axisDates: [Date] {
        guard dates.count > 7 else { return dates }
        return dates.enumerated().compactMap { index, date in index % 6 == 0 || index == dates.count - 1 ? date : nil }
    }
    func contains(_ date: Date) -> Bool { date >= start && date < end }
}

struct SleepTrendDay: Identifiable {
    let date: Date
    let asleepMinutes: Int
    let efficiency: Double?
    let deepShare: Double?
    var id: Date { date }

    static func summarize(_ records: [SleepRecord]) -> [SleepTrendDay] {
        Dictionary(grouping: records.filter(\.hasSleepDuration), by: \.day).map { date, values in
            let asleep = values.reduce(0) { $0 + $1.asleepMinutes }
            let bed = values.reduce(0) { $0 + $1.inBedMinutes }
            let efficiency = values.allSatisfy { $0.efficiency != nil } && bed > 0 ? Double(asleep) / Double(bed) * 100 : nil
            let deep = values.allSatisfy { $0.deepShare != nil } && asleep > 0
                ? Double(values.reduce(0) { $0 + $1.minutes(.deep) }) / Double(asleep) * 100 : nil
            return SleepTrendDay(date: date, asleepMinutes: asleep, efficiency: efficiency, deepShare: deep)
        }.sorted { $0.date < $1.date }
    }
}

struct SleepBackup: Codable {
    var version = 2
    var exportedAt = Date()
    var records: [SleepPayload]
    static func decode(_ data: Data) throws -> SleepBackup {
        guard data.count <= 10_000_000 else { throw SleepDataError.tooLarge }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(Self.self, from: data)
        guard (1...2).contains(backup.version) else { throw SleepDataError.unsupportedVersion }
        try backup.records.forEach { try $0.validate() }
        return backup
    }
    func encode() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }
}

// Transport boundaries use value types, so SwiftData objects never cross actors.
protocol SleepSyncClient: Sendable {
    func upload(_ records: [SleepPayload]) async throws
    func download(since: Date?) async throws -> [SleepPayload]
}

enum SampleSleepRecords {
    static func makeMonth(now: Date = .now, calendar: Calendar = .current) -> [SleepRecord] {
        (0..<30).map { offset in
            let todayEnd = calendar.date(byAdding: .minute, value: 7 * 60 + 54, to: calendar.startOfDay(for: now))!
            let shift = now < todayEnd ? 1 : 0
            let morning = calendar.date(byAdding: .day, value: -offset - shift, to: calendar.startOfDay(for: now))!
            let end = calendar.date(byAdding: .minute, value: 7 * 60 + 12 + (offset * 13 % 42), to: morning)!
            let pattern: [(SleepStage, Int)] = [
                (.light, 24), (.deep, 42), (.light, 38), (.rem, 25), (.awake, 4),
                (.light, 32), (.deep, 38), (.light, 46), (.rem, 35), (.awake, 8),
                (.light, 39), (.deep, 22), (.light, 33), (.rem, 47), (.light, 37 + offset * 7 % 47)
            ]
            let total = pattern.map(\.1).reduce(0, +)
            let start = end.addingTimeInterval(-Double(total) * 60)
            var cursor = start
            let segments = pattern.map { stage, minutes in
                let next = cursor.addingTimeInterval(Double(minutes) * 60)
                defer { cursor = next }
                return SleepSegment(stage: stage, start: cursor, end: next)
            }
            let heart = stride(from: 0, through: total, by: 15).enumerated().map { index, minute in
                HeartSample(date: start.addingTimeInterval(Double(minute) * 60), bpm: 56 + sin(Double(index) * 0.72) * 5 + Double(offset % 4))
            }
            return SleepRecord(SleepPayload(id: UUID(), start: start, end: end, source: .sample, segments: segments,
                heartSamples: heart, averageHeartRate: heart.map(\.bpm).reduce(0, +) / Double(heart.count),
                averageSpO2: 97 + Double(offset % 3) * 0.4, averageRespiratoryRate: 14.2 + Double(offset % 4) * 0.3, note: ""))
        }
    }
}
