import Foundation

/// Original synthesis only: instrument names describe timbres, never sampled recordings.
struct GroveNoise: Identifiable, Equatable, Sendable {
    enum Category: String, CaseIterable, Sendable {
        case music, nature, noise

        var title: String {
            switch self {
            case .music: return "助眠音乐"
            case .nature: return "自然音景"
            case .noise: return "柔和噪声"
            }
        }
    }

    let id: Int
    let title: String
    // Retained for the existing three artwork palettes; category describes the actual audio.
    let family: Int
    let softness: Float
    let pulse: Double

    var category: Category { id < 18 ? .music : id < 22 ? .nature : .noise }
    var descriptor: String { Self.descriptors.indices.contains(id) ? Self.descriptors[id] : "原创合成声音" }
    var synthesisDescription: String { "原创合成音色，非实地或乐器录音" }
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
            "颂钵长息", "低笛暮色", "檐下细雨", "缓潮海岸", "山溪水滴", "松间轻风", "柔和白噪", "深沉棕噪"
        ]
        return titles.enumerated().map { id, title in
            Self(id: id, title: title, family: id / 8, softness: Float(id % 8) / 10, pulse: 0)
        }
    }()

    private static let descriptors = [
        "合成钢琴 · C大调舒缓分句", "合成毡音琴 · 降E大调慢拍", "合成竖琴 · D五声音阶琶音", "合成拇指琴 · G大调交错拨奏",
        "合成八音盒 · A大调稀疏旋律", "合成木琴 · F大调摇篮曲", "合成尼龙弦 · E小调分解和弦", "合成扬琴 · D小调双音回响",
        "合成竹笛 · G五声音阶长句", "合成弦乐 · 降B大调缓慢和声", "合成风琴 · F大调低音持续", "合成玻璃铃 · E大调星点回声",
        "合成无词人声 · A小调流动和声", "合成颤音琴 · 降D大调轻颤", "合成钢片琴 · B大调高低应答", "合成暖音垫 · C小调缓缓起伏",
        "合成颂钵 · D音泛音长鸣", "合成低笛 · 降E五声音阶低吟", "合成雨声 · 细密雨幕与零星水滴", "合成海潮 · 双层缓浪与退潮沙声",
        "合成溪流 · 连续流水与清脆水珠", "合成林风 · 柔风起伏与远处风鸣", "合成白噪 · 均匀宽频轻沙声", "合成棕噪 · 平稳低频深鸣"
    ]

    /// A 32-second, mono PCM loop rendered on the player's existing background task.
    func samples(rate: Int = 22050, seconds: Int = 32) -> [Float] {
        GroveSoundRenderer.render(id: id, rate: rate, seconds: seconds)
    }
}
