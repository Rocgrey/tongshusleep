import Foundation

/// Transient playback evidence only. Never creates sleep records or health samples.
struct SmartSleepStop {
    enum Evidence: Equatable { case stages, estimated }
    static let fadeDuration: TimeInterval = 180
    let started: Date
    private(set) var evidence: Evidence?
    private(set) var fadeStart: Date?
    private var quietSince: Date?
    private var lastQuiet: Date?
    private var pulses: [(date: Date, bpm: Int)] = []
    private var removed = false
    private var lastStageEnd: Date?

    init(started: Date) { self.started = started }

    mutating func receive(_ event: STQCSleepEvent, value: Int, now: Date) {
        switch event {
        case .wear:
            guard value == 1 || value == 2 else { return }
            if value == 2 || removed {
                self = Self(started: now)
                removed = value == 2
            }
        case .movement:
            guard !removed else { return }
            if value != 0 {
                quietSince = nil
                lastQuiet = nil
                pulses.removeAll()
                if evidence == .estimated { clearFade() }
            } else {
                if lastQuiet.map({ now.timeIntervalSince($0) > 120 }) ?? true {
                    quietSince = now
                    pulses.removeAll()
                }
                lastQuiet = now
            }
        case .pulse:
            guard !removed, quietSince != nil, (30...220).contains(value),
                  pulses.last.map({ now.timeIntervalSince($0.date) >= 30 }) ?? true else { return }
            pulses.append((now, value))
            pulses.removeAll { now.timeIntervalSince($0.date) > 600 }
        default: break
        }
    }

    // Only sleep-specific motion reports count. Silence or ordinary inactivity is not sleep.
    private func auxiliaryEvidence(at now: Date) -> Bool {
        guard let quietSince, let lastQuiet, now.timeIntervalSince(lastQuiet) <= 90,
              lastQuiet.timeIntervalSince(quietSince) >= 300, pulses.count >= 5,
              let first = pulses.first, let last = pulses.last,
              last.date.timeIntervalSince(first.date) >= 240, now.timeIntervalSince(last.date) <= 90 else { return false }
        let recent = pulses.suffix(3).map(\.bpm)
        guard let high = recent.max(), let low = recent.min() else { return false }
        return high - low <= 5 && high + 5 <= min(first.bpm, pulses[1].bpm)
    }

    mutating func evaluate(_ segments: [SleepSegment]?, now: Date) {
        guard !removed, let segments, now >= started else { clearFade(); return }
        let current = segments.filter { $0.end > started }.sorted { $0.end < $1.end }
        guard current.allSatisfy({ $0.start < $0.end && $0.end <= now }) else { clearFade(); return }
        if let latest = current.last {
            // A duplicate report must not restart or abort an already confirmed fade.
            guard (latest.end == lastStageEnd || now.timeIntervalSince(latest.end) <= 180), latest.stage.isAsleep else {
                clearFade()
                quietSince = nil
                lastQuiet = nil
                pulses.removeAll()
                return
            }
            var beginning = latest.start
            for previous in current.dropLast().reversed() {
                guard previous.end <= beginning else { clearFade(); return }
                guard previous.end == beginning, previous.stage.isAsleep else { break }
                beginning = previous.start
            }
            guard latest.end.timeIntervalSince(max(started, beginning)) >= 300 else { clearFade(); return }
            lastStageEnd = latest.end
            evidence = .stages
        } else if auxiliaryEvidence(at: now) {
            lastStageEnd = nil
            evidence = .estimated
        } else {
            clearFade()
            return
        }
        if fadeStart == nil { fadeStart = now }
    }

    mutating func refresh(at now: Date) {
        if evidence == .estimated && !auxiliaryEvidence(at: now) { clearFade() }
    }

    private mutating func clearFade() {
        fadeStart = nil
        evidence = nil
        lastStageEnd = nil
    }

    func gain(at now: Date) -> Float {
        guard let fadeStart else { return 1 }
        return Float(max(0, min(1, 1 - now.timeIntervalSince(fadeStart) / Self.fadeDuration)))
    }
}
