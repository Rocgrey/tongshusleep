import Foundation

/// Stable artwork IDs; licensed recordings replace music/nature presets without changing navigation.
struct GroveNoise: Identifiable, Equatable, Sendable {
    enum Category: String, CaseIterable, Sendable {
        case music, nature, noise

        var title: String {
            switch self {
            case .music: return "降频放松"
            case .nature: return "屏蔽噪音"
            case .noise: return "安抚情绪"
            }
        }
    }

    let id: Int
    let title: String
    // Retained for the existing three artwork palettes; category describes the actual audio.
    let family: Int
    let softness: Float
    let pulse: Double

    var category: Category {
        if [12,13,14,17,18,19,20,21,22,23].contains(id) { return .nature }
        if [0,1,4,5,8,10].contains(id) { return .music }
        return .noise
    }
    var recording: SleepAudioRecording? { SleepAudioRecording.recording(for: id) }
    var descriptor: String { recording?.descriptor ?? (id == 22 ? "柔和粉噪 · 减弱高频" : id == 23 ? "深沉棕噪 · 平稳低频" : "音源暂不可用") }
    var synthesisDescription: String { recording?.credit ?? "原创合成噪声，非实地或乐器录音" }
    var symbol: String {
        switch id {
        case 0, 1, 10: return "pianokeys"
        case 2, 6, 7: return "guitars"
        case 3, 5, 13: return "music.note"
        case 4, 14: return "sparkles"
        case 8, 17, 21: return "wind"
        case 9: return "music.note.list"
        case 11, 16: return "bell"
        case 12: return "waveform"
        case 15: return "waveform.path"
        case 18: return "cloud.rain.fill"
        case 19: return "water.waves"
        case 20: return "drop.fill"
        default: return "waveform"
        }
    }

    static let library: [Self] = {
        let titles = [
            "月光琴语", "毡音晚安", "星河竖琴", "拇指琴梦", "八音盒夜曲", "木琴摇篮", "尼龙弦低语", "扬琴微光",
            "竹笛远山", "弦乐云层", "风琴静室", "玻璃星铃", "无词和声", "颤音琴月影", "钢片琴雪夜", "暖波慢舞",
            "颂钵长息", "低笛暮色", "檐下细雨", "缓潮海岸", "山溪水滴", "松间轻风", "柔和粉噪", "深沉棕噪"
        ]
        return titles.enumerated().map { id, title in
            Self(id: id, title: SleepAudioRecording.recording(for: id)?.title ?? title, family: id / 8, softness: Float(id % 8) / 10, pulse: 0)
        }
    }()

    /// A 32-second, mono PCM loop rendered on the player's existing background task.
    func samples(rate: Int = 22050, seconds: Int = 32) -> [Float] {
        GroveSoundRenderer.render(id: id, rate: rate, seconds: seconds)
    }
}
