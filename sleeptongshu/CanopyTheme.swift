import SwiftUI
import AVFoundation

private struct CanopyRevisionKey: EnvironmentKey { static let defaultValue = "pineglass" }
private struct CanopyForceStillKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var canopyForceStill: Bool {
        get { self[CanopyForceStillKey.self] }
        set { self[CanopyForceStillKey.self] = newValue }
    }
    var canopyRevision: String {
        get { self[CanopyRevisionKey.self] }
        set { self[CanopyRevisionKey.self] = newValue }
    }
}

/// The demo's five base pigments are the single source for every appearance.
struct CanopyRGB: Equatable {
    let r: Double
    let g: Double
    let b: Double
    init(_ hex: UInt32) {
        r = Double((hex >> 16) & 255) / 255
        g = Double((hex >> 8) & 255) / 255
        b = Double(hex & 255) / 255
    }
    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
    func mix(_ other: Self, _ amount: Double) -> Self {
        let t = min(1, max(0, amount))
        return Self(r: r + (other.r-r)*t, g: g + (other.g-g)*t, b: b + (other.b-b)*t)
    }
    var luminance: Double {
        func linear(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }
    func contrast(_ other: Self) -> Double {
        (max(luminance, other.luminance) + 0.05) / (min(luminance, other.luminance) + 0.05)
    }
    var uiColor: UIColor { UIColor(red: r, green: g, blue: b, alpha: 1) }
    var color: Color { Color(uiColor: uiColor) }
    /// Move toward the most legible endpoint, retaining the original hue where possible.
    func readable(on backgrounds: [Self], minimum: Double = 4.8) -> Self {
        let light = Self(0xFFFFFF), dark = Self(0x000000)
        let endpoint = backgrounds.map { light.contrast($0) }.min()! >= backgrounds.map { dark.contrast($0) }.min()! ? light : dark
        for step in 0...100 {
            let candidate = mix(endpoint, Double(step)/100)
            if backgrounds.allSatisfy({ candidate.contrast($0) >= minimum }) { return candidate }
        }
        return endpoint
    }
}

enum CanopyPalette: String, CaseIterable, Identifiable {
    case mist, pine, blush, sage, violet, blue, olive
    case coral, apricot, marigold, persimmon, rose, peach, raspberry
    var id: String { rawValue }
    var title: String { ["雾灰", "松绿", "藕粉", "鼠尾草", "雾紫", "雾蓝", "橄榄", "珊瑚晴光", "杏子奶糖", "金盏暖阳", "柿子晚霞", "玫瑰心情", "蜜桃微风", "莓果拥抱"][Self.allCases.firstIndex(of: self)!] }
    var isWarm: Bool { Self.allCases.firstIndex(of: self)! >= 7 }
    var pigments: [CanopyRGB] {
        let values: [UInt32]
        switch self {
        case .mist: values = [0x6F7C80,0x404547,0xA1AAAB,0xF0DEBD,0x1E2325]
        case .pine: values = [0x3D5749,0x2D3626,0x80838E,0xF0DEBD,0x161E18]
        case .blush: values = [0xCFB7BC,0x858479,0xD6DAEB,0xFDF9EE,0x26231F]
        case .sage: values = [0xB4C2B6,0x857979,0xE0CEE0,0xFDF9EE,0x262120]
        case .violet: values = [0xC6B7CF,0x7C7582,0xD5DEDD,0xFDF9EE,0x211E25]
        case .blue: values = [0xB6C2CF,0x97979C,0xDBDDDA,0xFDF9EE,0x222428]
        case .olive: values = [0xC1C2A7,0x778585,0xEBD6CE,0xFDF9EE,0x202725]
        case .coral: values = [0xF5776B,0x8E393E,0xF7B5A1,0xFFF1DB,0x2B1B22]
        case .apricot: values = [0xF5A24B,0x885336,0xECC190,0xFFF3D9,0x29201D]
        case .marigold: values = [0xE9B939,0x75602C,0xEBCB72,0xFFF7D6,0x26221A]
        case .persimmon: values = [0xEA7044,0x8A4036,0xF1A77D,0xFFF0DA,0x2B1E20]
        case .rose: values = [0xEC779C,0x873F62,0xE8AEC5,0xFFF0E8,0x2A1C29]
        case .peach: values = [0xF6A08D,0x955B62,0xF4C8AD,0xFFF3DF,0x2B2024]
        case .raspberry: values = [0xD96185,0x79384D,0xE9A7B3,0xFFEBDD,0x291B25]
        }
        return values.map(CanopyRGB.init)
    }
}

enum CanopyTexture: String, CaseIterable, Identifiable {
    case standard, glass, frost, darkFrost
    var id: String { rawValue }
    var title: String { switch self { case .standard: "标准"; case .glass: "磨砂玻璃"; case .frost: "毛玻璃"; case .darkFrost: "磨砂深色" } }
    var pigmentOpacity: Double { switch self { case .standard: 1; case .glass: 0.90; case .frost: 0.86; case .darkFrost: 0.94 } }
}

struct CanopyTokens {
    let pigments: [CanopyRGB]
    let background: CanopyRGB
    let surface: CanopyRGB
    let ink: CanopyRGB
    let muted: CanopyRGB
    let accent: CanopyRGB
    let onAccent: CanopyRGB
    let line: CanopyRGB
    let night: Bool
    let legibleSurfaces: [CanopyRGB]
    init(palette: CanopyPalette, night: Bool, texture: CanopyTexture) {
        let night = night || texture == .darkFrost
        let p = palette.pigments, white = CanopyRGB(0xFFFFFF)
        pigments = p; self.night = night
        background = night ? p[4].mix(white, 0.08) : p[3].mix(white, 0.35)
        // The tint floor constrains material contrast even over moving ambient light.
        surface = texture == .darkFrost ? p[4].mix(white, 0.10) : night ? p[4].mix(white, 0.16) : p[3].mix(white, 0.85)
        let surfaces = [background,surface,surface.mix(CanopyRGB(0),1-texture.pigmentOpacity),surface.mix(white,1-texture.pigmentOpacity)]
        legibleSurfaces = surfaces
        ink = p[3].readable(on: surfaces)
        muted = p[2].readable(on: surfaces)
        accent = p[0].mix(night ? p[3] : p[4], night ? (palette.isWarm ? 0.18 : 0.58) : 0.32).readable(on: surfaces)
        onAccent = p[3].readable(on: [accent,accent.mix(background,0.04),accent.mix(surface,0.04)],minimum: 7)
        line = p[2].mix(surface, 0.62)
    }
    func tint(_ index: Int) -> CanopyRGB {
        let seed = pigments[[3,2,0,3,2][index % 5]]
        return seed.readable(on: legibleSurfaces)
    }
    /// Metric identities remain distinct when the decorative palette changes.
    func chart(_ index: Int) -> CanopyRGB {
        let day: [UInt32] = [0xC52254, 0x145BD1, 0x00796B, 0x8240BF, 0x4656BB, 0x267823, 0xA85D00, 0xC34713]
        let dark: [UInt32] = [0xFF7196, 0x59A5FF, 0x22D9B5, 0xC084FC, 0x93A0FF, 0x7CD65C, 0xFFBF47, 0xFF925A]
        return CanopyRGB((night ? dark : day)[index % day.count]).readable(on: legibleSurfaces)
    }
}

enum CanopyTheme {
    private static let catalog: [String: CanopyTokens] = {
        var values: [String: CanopyTokens] = [:]
        for palette in CanopyPalette.allCases { for night in [true,false] { for texture in CanopyTexture.allCases {
            values["\(palette.id)|\(night)|\(texture.id)"] = CanopyTokens(palette: palette,night: night,texture: texture)
        } } }
        return values
    }()
    static var palette: CanopyPalette { CanopyPalette(rawValue: UserDefaults.standard.string(forKey: "canopyPalette") ?? "pine") ?? .pine }
    static var texture: CanopyTexture { CanopyTexture(rawValue: UserDefaults.standard.string(forKey: "canopyTexture") ?? "glass") ?? .glass }
    static func tokens(night: Bool) -> CanopyTokens { catalog["\(palette.id)|\(night)|\(texture.id)"]! }
    static func color(_ value: @escaping (CanopyTokens) -> CanopyRGB) -> Color {
        // UIKit can resolve an existing Color again after a live palette change.
        return Color(uiColor: UIColor { traits in
            value(tokens(night: traits.userInterfaceStyle == .dark)).uiColor
        })
    }
    static func foreground(on color: Color, scheme: ColorScheme) -> Color {
        let ui = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        let pigment = CanopyRGB(r: r, g: g, b: b)
        let tokens = tokens(night: scheme == .dark)
        let backgrounds = [pigment,pigment.mix(tokens.background,0.06),pigment.mix(tokens.surface,0.06)]
        return CanopyRGB(0xFDF9EE).readable(on: backgrounds, minimum: 7).color
    }
}

struct CanopyAppearanceView: View {
    @EnvironmentObject private var routes: AppRoutes
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("canopyPalette") private var palette = "pine"
    @AppStorage("canopyNight") private var night = true
    @AppStorage("canopyTexture") private var texture = "glass"
    @AppStorage("canopyStory") private var story = "breathing"
    @AppStorage("canopyOpeningSoundEnabled") private var openingSound = true
    @AppStorage("canopyYawnVoice") private var yawnVoice = CanopyYawnVoice.adultFemale.rawValue
    @StateObject private var audioPreview = CanopyOpeningAudio()
    @State private var replay = false
    var body: some View {
        List {
            Section {
                GroveSectionBanner(title: "把夜晚调成喜欢的颜色", subtitle: "桐深睡眠", symbol: "moon.fill", color: .mint)
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                Toggle("夜间模式", isOn: $night).accessibilityIdentifier("canopyNight")
            }.listRowBackground(SleepPalette.surface)
            ForEach([false,true], id: \.self) { warm in
            Section(warm ? "暖色心情" : "柔和夜色") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 138), spacing: 12)], spacing: 12) {
                    ForEach(CanopyPalette.allCases.filter { $0.isWarm == warm }) { item in
                        Button { palette = item.rawValue } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 0) {
                                    ForEach(0..<4) { i in Rectangle().fill(item.pigments[i].color) }
                                }.frame(height: 36).clipShape(RoundedRectangle(cornerRadius: 8))
                                HStack(spacing: 6) {
                                    Text(item.title).font(.subheadline.weight(.medium))
                                    Spacer(minLength: 0)
                                    Image(systemName: palette == item.rawValue ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(palette == item.rawValue ? SleepPalette.teal : SleepPalette.muted)
                                }.foregroundStyle(SleepPalette.ink)
                            }.padding(12).frame(maxWidth: .infinity, minHeight: 92)
                                .background { CanopyCardSurface() }
                                .overlay { RoundedRectangle(cornerRadius: SleepPalette.Layout.radius).strokeBorder(palette == item.rawValue ? SleepPalette.teal : .clear, lineWidth: 2) }
                        }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("canopyPalette-" + item.id)
                            .accessibilityValue(palette == item.id ? "已选择" : "未选择")
                    }
                }.padding(.vertical, 6).listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            }.listRowBackground(Color.clear)
            }
            Section("界面质感") { Picker("质感", selection: $texture) { ForEach(CanopyTexture.allCases) { Text($0.title).tag($0.id) } } }.listRowBackground(SleepPalette.surface)
            Section("开场小故事") {
                Toggle("开场音乐与音效", isOn: $openingSound).accessibilityIdentifier("openingSoundSetting")
                Picker("故事", selection: $story) { ForEach(CanopyStory.allCases) { Text($0.title).tag($0.id) } }
                Picker("哈欠声音", selection: $yawnVoice) {
                    ForEach(CanopyYawnVoice.allCases) { Text($0.title).tag($0.id) }
                }.accessibilityIdentifier("canopyYawnVoicePicker")
                Button {
                    if audioPreview.playing { audioPreview.stop() }
                    else { audioPreview.play(story: .yawn) }
                } label: {
                    Label(audioPreview.playing ? "停止试听" : "试听哈欠声", systemImage: audioPreview.playing ? "stop.fill" : "speaker.wave.2")
                }.accessibilityIdentifier("previewYawnVoice")
                Text("合成人声音色，仅在「哈欠传染」故事播放。").font(.caption).foregroundStyle(SleepPalette.muted)
                if let message = audioPreview.message { Text(message).font(.caption) }
                Button("重播开场与引导") { replay = true }.accessibilityIdentifier("canopyReplay")
            }.listRowBackground(SleepPalette.surface)
        }.scrollContentBackground(.hidden).background { CanopyBackdrop() }
            .navigationTitle("外观").navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
            .onChange(of: yawnVoice) { _, _ in audioPreview.stop() }
            .onChange(of: openingSound) { _, _ in audioPreview.stop() }
            .onChange(of: replay) { _, _ in audioPreview.stop() }
            .onDisappear { audioPreview.stop() }
            .onChange(of: scenePhase) { _, phase in if phase != .active { audioPreview.stop() } }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in audioPreview.stop() }
            .fullScreenCover(isPresented: $replay) { CanopyOpeningView(needsOnboarding: true) { route in replay = false; if let route { routes.receive(route) } } }
    }
}
