import Foundation
import Combine
import CryptoKit

struct ClassroomItem: Codable, Identifiable, Hashable {
    let id: String
    var title: String
    var summary: String
    var body: String
    var kind: String
    var category: String
    var cover: String
    var media_url: String?
    var duration: Double?
    var preview_seconds: Double?
    var parent_id: String?
    var sort_order: Int
    var route: String
    var featured: Bool
    var updated_at: Double
    var external_url: String?
    var mediaURL: URL? { Self.https(media_url) }
    /// Match the website's paid series; articles, tools and the complete first lesson stay free.
    var requiresMembership: Bool {
        guard id != "course-l1", mediaURL?.path != "/video/course-l1.mp4" else { return false }
        return ["course-l2", "course-l3", "course-l4", "course-l5", "cbti-video", "sleep-harm-video"].contains(id)
            || (kind == "chapter" && ["insomnia-course", "cbti", "sleep-harm"].contains(parent_id ?? ""))
    }
    /// Stable series IDs keep these headings consistent with older published catalogs.
    var readerTitle: String {
        switch id {
        case "insomnia-course": return "失眠诊疗指南学习"
        case "cbti": return "改善睡眠方法"
        case "sleep-harm": return "失眠的危害"
        default: break
        }
        return switch (id, title) {
        case ("course-l1", "失眠症的诊断与病因"): "为什么会失眠？"
        case ("course-l2", "失眠症的危害"): "睡不好，会带来哪些影响？"
        case ("sleep-harm", "失眠到底在消耗什么？"), ("sleep-harm-video", "失眠到底在消耗什么？"),
             ("sleep-harm", "失眠到底在消耗什么"), ("sleep-harm-video", "失眠到底在消耗什么"): "睡不好，会带来哪些影响？"
        default: title
        }
    }
    /// Keep publisher-supplied chapter art; replace legacy series art only for these known videos.
    func resolvedCover(seriesCover: String? = nil) -> String {
        let supplied = cover.trimmingCharacters(in: .whitespacesAndNewlines)
        let coverURL = Self.https(supplied)
        let officialSeriesArt = coverURL?.host?.lowercased() == "sleep.tongshugene.net"
            && coverURL?.path == "/assets/video/course-cover.jpg"
        let legacySeriesArt = supplied.isEmpty || supplied == "course-cover" || supplied == seriesCover
            || officialSeriesArt
        if legacySeriesArt, let video = mediaURL, video.host?.lowercased() == "vid.sleep.phoenixtreeai.com",
           let chapter = (1...5).first(where: { video.path == "/video/course-l\($0).mp4" }) {
            return "course-l\(chapter)"
        }
        return supplied.isEmpty ? (seriesCover ?? supplied) : supplied
    }
    var purchaseURL: URL? {
        guard let url = Self.https(external_url), let host = url.host?.lowercased(),
              ["3.cn", "jd.com", "www.jd.com", "item.jd.com", "item.m.jd.com"].contains(host) else { return nil }
        return url
    }
    static func https(_ text: String?) -> URL? {
        guard let text, let url = URL(string: text), url.scheme == "https", url.host != nil,
              url.user == nil, url.password == nil else { return nil }
        return url
    }
}
struct ContentPage: Decodable { let items: [ClassroomItem]; let total: Int; let catalog_initialized: Bool? }

@MainActor final class ContentStore: ObservableObject {
    @Published private(set) var items: [ClassroomItem] = []
    @Published private(set) var message: String?
    @Published private(set) var isLoading = false
    @Published private(set) var refreshedAt: Date?
    @Published private(set) var hasRemoteCatalog = false
    @Published private(set) var canOpenBundledLibrary = false
    private var hasManagedCatalog = false
    private var service = ""
    private var bundled: [ClassroomItem] = []
    private let directory: URL
    init(directory: URL = .applicationSupportDirectory.appendingPathComponent("ContentCache")) {
        self.directory = directory
        if let url = Bundle.main.url(forResource: "ClassroomCatalog", withExtension: "json"),
           let data = try? Data(contentsOf: url), let bundled = try? JSONDecoder().decode([ClassroomItem].self, from: data) { items = bundled; self.bundled = bundled }
    }
    var courses: [ClassroomItem] { items.filter { $0.kind == "course" } }
    var articles: [ClassroomItem] { items.filter { $0.kind == "article" } }
    func children(_ id: String) -> [ClassroomItem] {
        items.filter { $0.parent_id == id }.sorted { $0.sort_order == $1.sort_order ? $0.id < $1.id : $0.sort_order < $1.sort_order }
    }
    func playableLessons(for item: ClassroomItem) -> [ClassroomItem] {
        let chapters = children(item.parent_id ?? item.id).filter { $0.mediaURL != nil }
        return chapters.isEmpty ? (item.mediaURL == nil ? [] : [item]) : chapters
    }
    func daily(on date: Date = .now) -> ClassroomItem? {
        let list = articles.sorted { $0.id < $1.id }
        guard !list.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0
        return list[abs(day) % list.count]
    }
    func refresh(client: APIClient, force: Bool = false) async {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing"), !ProcessInfo.processInfo.arguments.contains("-ui-testing-live-content") {
            items = bundled; hasRemoteCatalog = false; message = "界面测试 · 随 App 内容，非线上目录"
            return
        }
        #endif
        guard !isLoading else { return }
        if service != client.serviceID {
            service = client.serviceID; refreshedAt = nil
            items = bundled; hasRemoteCatalog = false
            canOpenBundledLibrary = false
            hasManagedCatalog = FileManager.default.fileExists(atPath: managedURL(service).path)
            if let data = try? Data(contentsOf: cacheURL(service)), let cached = try? JSONDecoder().decode([ClassroomItem].self, from: data) { items = cached; hasRemoteCatalog = true }
            if hasRemoteCatalog && !items.isEmpty { hasManagedCatalog = true }
        }
        guard force || refreshedAt.map({ Date.now.timeIntervalSince($0) > 60 }) ?? true else { return }
        isLoading = true; defer { isLoading = false }
        do {
            var collected: [ClassroomItem] = [], page = 1
            var initialized: Bool?
            while true {
                let bytes = try await client.request("content/items", query: [.init(name: "page", value: "\(page)"), .init(name: "page_size", value: "100")])
                let result = try JSONDecoder().decode(ContentPage.self, from: bytes)
                if page == 1 { initialized = result.catalog_initialized }
                collected += result.items
                if collected.count >= result.total || result.items.isEmpty { break }
                page += 1
                guard page <= 100 else { throw APIError.invalidResponse }
            }
            guard !Task.isCancelled else { return }
            // Only an explicit server state distinguishes an unconfigured catalog from takedowns.
            if initialized == false, collected.isEmpty {
                items = bundled; refreshedAt = .now; message = nil; hasRemoteCatalog = false
                canOpenBundledLibrary = false
                try? FileManager.default.removeItem(at: cacheURL(service))
                return
            }
            items = collected; refreshedAt = .now; message = nil; hasRemoteCatalog = true
            hasManagedCatalog = hasManagedCatalog || initialized == true || !collected.isEmpty
            canOpenBundledLibrary = collected.isEmpty && initialized == nil && !hasManagedCatalog
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if hasManagedCatalog { try Data([1]).write(to: managedURL(service), options: .atomic) }
            try JSONEncoder().encode(items).write(to: cacheURL(service), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch { message = "内容服务暂不可用，当前显示本机保存内容。下次刷新再检查。" }
    }
    func openBundledLibrary() {
        guard canOpenBundledLibrary, !hasManagedCatalog else { return }
        items = bundled; hasRemoteCatalog = false; canOpenBundledLibrary = false
        message = "正在查看随 App 课堂内容"
    }
    func freshItem(_ id: String, client: APIClient, forceRemote: Bool = false) async throws -> ClassroomItem {
        // Before the additive API is deployed, actual bundled content remains usable.
        // After receiving a server catalog, never restore server-unpublished items.
        if !forceRemote, !hasRemoteCatalog, let local = bundled.first(where: { $0.id == id }) { return local }
        do { return try JSONDecoder().decode(ClassroomItem.self, from: await client.request("content/items/" + id)) }
        catch let error as APIError {
            if case .business(404, _) = error { items.removeAll { $0.id == id || $0.parent_id == id } }
            throw error
        }
    }
    private func cacheURL(_ service: String) -> URL {
        directory.appendingPathComponent(SHA256.hash(data: Data(service.utf8)).map { String(format: "%02x", $0) }.joined() + ".json")
    }
    private func managedURL(_ service: String) -> URL { cacheURL(service).appendingPathExtension("managed") }
}
struct LessonProgress: Codable { var seconds: Double; var duration: Double; var updatedAt: Date }
enum LearningProgress {
    static func key(service: String, user: Int, item: String) -> String {
        "lesson." + SHA256.hash(data: Data("\(service)|\(user)|\(item)".utf8)).map { String(format: "%02x", $0) }.joined()
    }
    static func read(_ key: String) -> LessonProgress? { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(LessonProgress.self, from: $0) } }
    static func save(_ value: LessonProgress, key: String) {
        guard value.seconds.isFinite, value.duration.isFinite, value.seconds >= 0 else { return }
        UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key)
    }
}
