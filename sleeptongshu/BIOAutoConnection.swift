import Foundation

/// Selection only: matching advertisements still go through normal GATT inspection.
struct BIOAutoConnectionPolicy {
    var excluded: Set<UUID> = []
    private(set) var isPaused = false
    private var failures: [UUID: Int] = [:]
    private var retryDates: [UUID: Date] = [:]
    private var advertisementRequired: Set<UUID> = []

    func canRetrieve(_ id: UUID) -> Bool { !advertisementRequired.contains(id) }

    static func recognizes(_ name: String) -> Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "") == "BIO7349"
    }

    func preferred(in devices: [RememberedDevice]) -> RememberedDevice? {
        devices.filter {
            guard !excluded.contains($0.id) else { return false }
            switch DevicePresentation.family($0.name) {
            case .bio7349, .kb06, .kb09, .hk50, .hk90:
                return $0.verifiedConnection == true || $0.verifiedWearable == true
            case .e910:
                return $0.verifiedRing == true || $0.verifiedConnection == true
            case .other:
                return false
            }
        }.max { $0.lastConnected < $1.lastConnected }
    }

    func accepts(id: UUID, remembered: [RememberedDevice], now: Date = .now) -> Bool {
        guard !isPaused, !excluded.contains(id), retryDates[id].map({ $0 <= now }) ?? true else { return false }
        return preferred(in: remembered)?.id == id
    }

    mutating func pause() { isPaused = true }

    mutating func resume() {
        isPaused = false
        failures.removeAll()
        retryDates.removeAll()
        advertisementRequired.removeAll()
    }

    mutating func succeeded(_ id: UUID) {
        failures[id] = nil
        retryDates[id] = nil
        advertisementRequired.remove(id)
    }

    @discardableResult
    mutating func failed(_ id: UUID, now: Date = .now) -> TimeInterval {
        let count = min(4, (failures[id] ?? 0) + 1)
        let delay: TimeInterval = [5, 15, 60, 300][count - 1]
        failures[id] = count
        retryDates[id] = now.addingTimeInterval(delay)
        advertisementRequired.insert(id)
        return delay
    }
}
