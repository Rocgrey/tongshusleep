import Foundation

struct SleepAudioRecording: Decodable, Equatable, Sendable, Identifiable {
    let id: Int
    let title: String
    let originalTitle: String
    let artist: String
    let descriptor: String
    let file: String
    let sourceURL: URL
    let downloadURL: URL
    let license: String
    let licenseURL: URL
    let changes: String
    let duration: Double
    let sha256: String

    var credit: String { "\(originalTitle) — \(artist) · \(license)" }
    var resourceURL: URL? {
        let name = (file as NSString).deletingPathExtension
        let ext = (file as NSString).pathExtension
        return Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "SleepAudio") ??
            Bundle.main.url(forResource: name, withExtension: ext)
    }
    static let catalog: [Self] = {
        guard let url = Bundle.main.url(forResource: "SleepAudioCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url), let rows = try? JSONDecoder().decode([Self].self, from: data) else { return [] }
        return rows
    }()
    static func recording(for id: Int) -> Self? { catalog.first { $0.id == id } }
}
