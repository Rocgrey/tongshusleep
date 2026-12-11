import Foundation
import Combine
import CryptoKit

/// Local-only reports, partitioned by service and stable account ID. No new cloud API.
@MainActor final class BIAStore: ObservableObject {
    @Published private(set) var reports: [BIAReport] = []
    @Published private(set) var scope: String?
    @Published private(set) var error: String?
    @Published private(set) var profile: BIAProfile?
    @Published private(set) var isLoadingProfile = false
    private let directory: URL?
    private let files = BIAFiles()
    private var revision = UUID()

    init(directory: URL?) { self.directory = directory }
    static func appStore() -> BIAStore {
        let testing = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        return BIAStore(directory: testing ? nil : base?.appendingPathComponent("bia-reports", isDirectory: true))
    }
    static func fileName(scope: String) -> String {
        SHA256.hash(data: Data(scope.utf8)).map { String(format: "%02x", $0) }.joined() + ".json"
    }
    func load(scope next: String?) {
        guard scope != next else { return }
        revision = UUID(); scope = next; reports = []; profile = nil; error = nil; isLoadingProfile = false
        guard let next, let directory else { return }
        isLoadingProfile = true
        let revision = revision, url = directory.appendingPathComponent(Self.fileName(scope: next))
        Task {
            do {
                let saved = try await files.read(url)
                let profile = try await files.readProfile(url.appendingPathExtension("profile"))
                guard self.revision == revision, self.scope == next else { return }
                self.reports = BIAReport.merge(self.reports, into: saved)
                self.profile = profile; self.isLoadingProfile = false
            } catch {
                guard self.revision == revision else { return }
                self.error = "本机体成分报告暂时无法读取，原文件已保留。"
                self.isLoadingProfile = false
            }
        }
    }
    func merge(_ incoming: [BIAReport], scope expected: String) async {
        guard scope == expected else { return }
        let revision = revision
        let incoming = incoming.map { row in
            var row = row
            if row.readingProfile == nil { row.readingProfile = profile }
            return row
        }
        do {
            if let directory {
                let saved = try await files.merge(incoming, url: directory.appendingPathComponent(Self.fileName(scope: expected)))
                guard self.revision == revision, scope == expected else { return }
                reports = BIAReport.merge(saved, into: reports)
            } else { reports = BIAReport.merge(incoming, into: reports) }
            error = nil
        } catch {
            guard self.revision == revision, scope == expected else { return }
            self.error = "体成分报告未能保存，请检查本机存储空间后重新读取。"
        }
    }
    func saveProfile(_ profile: BIAProfile, scope expected: String) async -> Bool {
        guard scope == expected, !isLoadingProfile else { return false }
        let revision = revision
        do {
            if let directory {
                try await files.saveProfile(profile, url: directory.appendingPathComponent(Self.fileName(scope: expected)).appendingPathExtension("profile"))
            }
            guard self.revision == revision, scope == expected else { return false }
            self.profile = profile; error = nil
            return true
        } catch {
            if self.revision == revision { self.error = "测量资料未能保存，请检查本机存储空间。" }
            return false
        }
    }
    func delete(_ id: String) async {
        guard let scope else { return }
        revision = UUID() // An initial read already in flight must not restore a deleted row.
        let revision = revision
        do {
            if let directory {
                let saved = try await files.delete(id, url: directory.appendingPathComponent(Self.fileName(scope: scope)))
                guard self.revision == revision else { return }
                reports = saved
            } else { reports.removeAll { $0.id == id } }
            error = nil
        } catch { if self.revision == revision { self.error = "报告未能删除，请稍后重试。" } }
    }
}

/// File read/modify/write stays on one actor; concurrent BLE callbacks cannot lose rows.
private actor BIAFiles {
    func readProfile(_ url: URL) throws -> BIAProfile? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try JSONDecoder().decode(BIAProfile.self, from: Data(contentsOf: url))
    }
    func saveProfile(_ profile: BIAProfile, url: URL) throws { try save(profile, url: url) }
    func read(_ url: URL) throws -> [BIAReport] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let original = try JSONDecoder().decode([BIAReport].self, from: Data(contentsOf: url))
        let corrected = try original.map { try $0.correctingProtocolFields() }
        if corrected != original {
            let backup = url.appendingPathExtension("before-protocol-v2")
            if !FileManager.default.fileExists(atPath: backup.path) { try FileManager.default.copyItem(at: url, to: backup) }
            try save(corrected, url: url)
        }
        return BIAReport.merge(corrected, into: [])
    }
    func merge(_ incoming: [BIAReport], url: URL) throws -> [BIAReport] {
        let result = BIAReport.merge(incoming, into: try read(url)); try save(result, url: url); return result
    }
    func delete(_ id: String, url: URL) throws -> [BIAReport] {
        let result = try read(url).filter { $0.id != id }; try save(result, url: url); return result
    }
    private func save<T: Encodable>(_ reports: T, url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(reports).write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
        var protected = url; var values = URLResourceValues(); values.isExcludedFromBackup = true
        try protected.setResourceValues(values)
    }
}
