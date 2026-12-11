import SwiftUI

/// Preference-based choices, not a claim that an audio track treats a sleep condition.
enum SleepSoundNeed: String, CaseIterable, Identifiable {
    case beforeBed, nightWaking, earlyWaking, lightSleep
    var id: String { rawValue }
    var title: String { switch self { case .beforeBed: "入睡前"; case .nightWaking: "夜里醒"; case .earlyWaking: "醒得早"; case .lightSleep: "睡得浅" } }
    var soundIDs: [Int] {
        switch self {
        case .beforeBed: [0,1,2,3,4,5]
        case .nightWaking: [18,23,10,12,13,14]
        case .earlyWaking: [19,6,7,8,9,11]
        case .lightSleep: [21,22,15,16,17,20]
        }
    }
    var cover: GroveNoise { GroveNoise.library[soundIDs[0]] }
}

struct SleepSoundSuggestions: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var help: MetricHelp?
    var body: some View {
        VStack(alignment: .leading,spacing: 16) {
            HStack {
                Text("此刻，想怎么放松？").font(.title2.weight(.semibold))
                Spacer(minLength: 0)
                Button { help = MetricHelp(title: "按感受选声音",body: "根据音色和节奏整理，帮助你更快找到喜欢的声音，不是疗效推荐。四种感受不会改变 PSQI 评分，也不会推断深睡或清醒次数。点击封面进入推荐列表，点选声音才开始播放。可随时切回全部 24 种。") } label: { Image(systemName: "info.circle").frame(width: 44,height: 44) }.accessibilityLabel("音乐推荐说明")
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()),count: typeSize.isAccessibilitySize ? 1 : 2),spacing: 14) {
                ForEach(SleepSoundNeed.allCases) { need in
                    NavigationLink { WhiteNoiseView(initialNeed: need) } label: {
                        VStack(alignment: .leading,spacing: 10) {
                            NoiseArtwork(sound: need.cover).aspectRatio(1.5,contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 16))
                            HStack { Text(need.title).font(.headline); Spacer(); Image(systemName: "arrow.right") }
                        }.foregroundStyle(SleepPalette.ink)
                    }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("soundNeed-" + need.id)
                }
            }
        }.sheet(item: $help) { MetricHelpSheet(help: $0) }
    }
}
