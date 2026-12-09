import SwiftUI
import AVFoundation

enum CanopyStory: String, CaseIterable, Identifiable, Sendable {
    case breathing, cradle, yawn, water
    var id: String { rawValue }
    var title: String { switch self { case .breathing: "聚散呼吸"; case .cradle: "摇篮入梦"; case .yawn: "哈欠传染"; case .water: "水球落下" } }
    var duration: Double { switch self { case .breathing: 5.2; case .cradle: 8.2; case .yawn: 6.6; case .water: 9.6 } }
}

enum CanopyMotion {
    /// Clamped interpolation makes one finite story, with no accumulated timers.
    static func value(_ t: Double, _ keys: [(Double, Double)]) -> Double {
        guard t > keys[0].0 else { return keys[0].1 }
        for i in 1..<keys.count where t <= keys[i].0 {
            let a = keys[i-1], b = keys[i]
            let x = (t-a.0)/(b.0-a.0), eased = x*x*(3-2*x)
            return a.1 + (b.1-a.1)*eased
        }
        return keys.last!.1
    }
    static func cradleAngle(_ p: Double) -> Double {
        value(p, [(0,0),(0.16,5.5),(0.34,-4.5),(0.50,3),(0.64,-1.8),(0.76,0.9),(0.86,-0.3),(1,0)])
    }
    static func waterY(_ p: Double) -> Double {
        value(p, [(0,-620),(0.04,-620),(0.20,0),(0.26,-14),(0.32,0),(0.38,-5),(0.44,0),(1,0)])
    }
    static func yawn(_ p: Double, delay: Double = 0) -> Double {
        value(p-delay, [(0,0),(0.18,0),(0.4,1),(0.52,1),(0.68,0),(1,0)])
    }
}

/// Only the small canvas advances at 30 Hz. Business views never observe its clock.
struct CanopyStoryScene: View {
    let story: CanopyStory
    var start = Date.now
    var still = false
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.canopyForceStill) private var forceStill
    private var reduceMotion: Bool { systemReduceMotion || forceStill }
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0/30, paused: still || reduceMotion || scenePhase != .active)) { tick in
            let p = still || reduceMotion ? 0.75 : min(1, max(0, tick.date.timeIntervalSince(start) / story.duration))
            Canvas { context, size in draw(context: &context, size: size, p: p) }
        }.accessibilityLabel(story.title).accessibilityIdentifier("canopyStoryScene")
    }
    private func draw(context: inout GraphicsContext, size: CGSize, p: Double) {
        let pigments = CanopyTheme.palette.pigments
        let cream = pigments[3].color, light = pigments[0].mix(pigments[3],0.42).color
        let line = pigments[4].mix(CanopyRGB(0),0.35).color
        let factor = min(size.width / 350, size.height / 360)
        let center = CGPoint(x: size.width/2,y: size.height/2)
        func block(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ angle: Double = 0, _ color: Color) {
            let rect = CGRect(x: -width*factor/2,y: -height*factor/2,width: width*factor,height: height*factor)
            var c = context
            c.translateBy(x: center.x+x*factor,y: center.y+y*factor)
            c.rotate(by: .degrees(angle))
            c.fill(Path(roundedRect: rect, cornerRadius: min(width,height)*factor/2), with: .color(color))
        }
        // Expressions are drawn in screen space after the bodies, keeping line width constant.
        func face(_ x: Double, _ y: Double, width: Double = 36, openness: Double = 0, tilt: Double = 0) {
            var c = context; c.translateBy(x: center.x+x*factor,y: center.y+y*factor); c.rotate(by: .degrees(tilt))
            let w = width*factor
            var eyes = Path()
            for s in [-1.0,1.0] {
                let cx = s*w*0.29
                if openness > 0.15 {
                    eyes.move(to: CGPoint(x: cx+s*w*0.12,y: (-4-4*openness)*factor))
                    eyes.addLine(to: CGPoint(x: cx-s*w*0.1,y: -4*factor))
                    eyes.addLine(to: CGPoint(x: cx+s*w*0.12,y: (-4+4*openness)*factor))
                } else {
                    eyes.move(to: CGPoint(x: cx-w*0.12,y: -4*factor))
                    eyes.addQuadCurve(to: CGPoint(x: cx+w*0.12,y: -4*factor), control: CGPoint(x: cx,y: -1*factor))
                }
            }
            c.stroke(eyes, with: .color(line), style: StrokeStyle(lineWidth: 2.6,lineCap: .round))
            if openness > 0.1 {
                let mouth = CGRect(x: -6*factor,y: 1*factor,width: 12*factor,height: (3+18*openness)*factor)
                c.fill(Path(ellipseIn: mouth),with: .color(line))
            } else {
                var mouth = Path(); mouth.move(to: CGPoint(x: -4*factor,y: 4*factor)); mouth.addQuadCurve(to: CGPoint(x: 4*factor,y: 4*factor), control: CGPoint(x: 0,y: 7*factor))
                c.stroke(mouth,with: .color(line),style: StrokeStyle(lineWidth: 2.2,lineCap: .round))
            }
        }
        func zzz(_ from: Double, x: Double = 90, y: Double = -70) {
            let amount = CanopyMotion.value(p, [(0,0),(from,0),(min(0.9,from+0.1),1),(0.96,0.8),(1,0)])
            guard amount > 0 else { return }
            var c = context; c.opacity = amount
            c.draw(Text("z z z").font(.system(size: 20,weight: .medium,design: .rounded)).foregroundColor(cream),
                   at: CGPoint(x: center.x+(x+14*amount)*factor,y: center.y+(y-20*amount)*factor))
        }
        switch story {
        case .breathing:
            let breath = CanopyMotion.value(p,[(0,0),(0.14,0),(0.4,1),(1,0)])
            for i in 0..<3 {
                let direction = Double(i-1)
                let y = direction*(61 + 42*breath - 26)
                block(0,y,120*(1.05-0.08*breath),48*(0.9+0.2*breath),direction*7*breath,i == 1 ? light : cream)
                face(0,y,width: 38,tilt: direction*7*breath)
            }
        case .cradle:
            let angle = CanopyMotion.cradleAngle(p)
            block(0,34,200,80,angle,cream)
            let shift = sin(angle * .pi/180)*90
            block(shift,-32,70+8*p,70-8*p,-angle*1.4,light)
            face(shift,-30,width: 30,tilt: -angle*1.4)
            face(0,42,width: 40,tilt: angle)
            zzz(0.58)
        case .yawn:
            let big = CanopyMotion.yawn(p), small = CanopyMotion.yawn(p,delay: 1.2/story.duration)
            block(-38,0,112*(1+0.08*big),112*(1+0.04*big),-2.5*big,cream)
            face(-38,0,width: 46,openness: big)
            block(84,28,76*(1+0.06*small),46*(1+0.1*small),3*small,light)
            face(84,27,width: 28,openness: small)
            zzz(0.64,x: 32,y: -84)
        case .water:
            let y = CanopyMotion.waterY(p)*factor
            let sx = CanopyMotion.value(p,[(0,0.72),(0.2,1.06),(0.26,0.955),(0.32,1.03),(0.38,0.985),(0.44,1.012),(0.54,0.99),(0.64,1.008),(0.74,0.996),(0.84,1.003),(1,1)])
            let sy = CanopyMotion.value(p,[(0,1.3),(0.2,0.88),(0.26,1.07),(0.32,0.96),(0.38,1.01),(0.44,0.992),(0.54,1.006),(0.64,0.996),(0.74,1.002),(1,1)])
            let w = min(size.width*0.94,330*factor)*sx, h = 188*factor*sy
            let x = center.x-w/2, bottom = center.y+105*factor+y
            let slosh = sin(p*18)*exp(-p*4)*18*factor
            var water = Path()
            water.move(to: CGPoint(x: x,y: bottom))
            water.addLine(to: CGPoint(x: x,y: bottom-h*0.45))
            water.addCurve(to: CGPoint(x: x+w,y: bottom-h*0.45),control1: CGPoint(x: x,y: bottom-h*1.35+slosh),control2: CGPoint(x: x+w,y: bottom-h*1.35-slosh))
            water.addLine(to: CGPoint(x: x+w,y: bottom)); water.closeSubpath()
            var c = context; c.opacity = CanopyMotion.value(p,[(0,0),(0.04,1),(0.94,1),(1,0.92)])
            c.fill(water,with: .color(cream))
            face(0,25 + y/max(factor,0.01),width: 42)
            zzz(0.62,x: 95,y: -40)
        }
    }
}

enum CanopyYawnVoice: String, CaseIterable, Identifiable, Sendable {
    case child, adultFemale, adultMale
    var id: String { rawValue }
    var title: String {
        switch self { case .child: "儿童"; case .adultFemale: "女生"; case .adultMale: "男生" }
    }
    var fundamental: Double {
        switch self { case .child: 250; case .adultFemale: 200; case .adultMale: 120 }
    }
    var formantScale: Double {
        switch self { case .child: 1.28; case .adultFemale: 1.12; case .adultMale: 1 }
    }
}

/// Finite pentatonic music plus a voiced, formant-filtered yawn approximation.
/// These are synthetic timbres, not recordings of people.
enum CanopyOpeningTone {
    private struct Resonator {
        let a1: Double, a2: Double, gain: Double
        var previous = 0.0, older = 0.0
        init(frequency: Double, bandwidth: Double, rate: Double) {
            let radius = exp(-Double.pi * bandwidth / rate)
            a1 = 2 * radius * cos(2 * .pi * frequency / rate)
            a2 = -radius * radius
            gain = 1 - radius
        }
        mutating func filter(_ input: Double) -> Double {
            let output = gain * input + a1 * previous + a2 * older
            older = previous; previous = output
            return output
        }
    }
    static func waveData(story: CanopyStory, voice: CanopyYawnVoice = .adultFemale) -> Data {
        waveData(yawn: story == .yawn, voice: voice)
    }
    static func waveData(yawn: Bool, voice: CanopyYawnVoice = .adultFemale) -> Data {
        let rate = 16000, count = rate * 10
        var samples = [Int16](); samples.reserveCapacity(count)
        let notes = [392.0,523.25,587.33,783.99,659.25,523.25]
        let scale = voice.formantScale
        var filters = [Resonator(frequency: 650 * scale, bandwidth: 95, rate: Double(rate)),
                       Resonator(frequency: 1100 * scale, bandwidth: 120, rate: Double(rate)),
                       Resonator(frequency: 2450 * scale, bandwidth: 180, rate: Double(rate))]
        var phase = 0.0
        for i in 0..<count {
            let t = Double(i)/Double(rate)
            var v = 0.0
            for n in 0..<18 {
                let age = t - Double(n)*0.55
                if age >= 0 && age < 1.4 {
                    let envelope = min(1,age/0.08)*pow(1-age/1.4,2)
                    v += sin(2 * .pi * notes[n%6]*age)*envelope*0.035
                    if n%3 == 0 { v += sin(2 * .pi * notes[n%6]/2*age)*envelope*0.018 }
                }
            }
            if yawn, t >= 1.25, t <= 4.55 {
                let age = (t - 1.25) / 3.3
                let pitch = voice.fundamental * (1.02 - 0.24 * age + 0.055 * sin(.pi * age))
                phase += pitch / Double(rate)
                // A periodic glottal source excites three vocal-tract resonances.
                // No random noise is mixed into the voice.
                var source = 0.0
                for harmonic in 1...24 {
                    let h = Double(harmonic)
                    source += sin(2 * .pi * h * phase) / pow(h, 1.25)
                }
                var vowel = 0.0
                for index in filters.indices { vowel += filters[index].filter(source) * [1.0, 0.7, 0.3][index] }
                let envelope = pow(sin(.pi * age), 1.4)
                v += tanh(vowel * 3.2) * 0.16 * envelope
            }
            let fade = min(1,t/0.1)*min(1,(10-t)/0.4)
            samples.append(Int16(max(-1,min(1,v*fade))*32767))
        }
        var data = Data()
        func text(_ s: String) { data.append(contentsOf: s.utf8) }
        func number<T: FixedWidthInteger>(_ value: T) { var v = value.littleEndian; withUnsafeBytes(of: &v) { data.append(contentsOf: $0) } }
        text("RIFF"); number(UInt32(36+count*2)); text("WAVEfmt "); number(UInt32(16)); number(UInt16(1)); number(UInt16(1)); number(UInt32(rate)); number(UInt32(rate*2)); number(UInt16(2)); number(UInt16(16)); text("data"); number(UInt32(count*2))
        for sample in samples { number(sample) }
        return data
    }
}

@MainActor final class CanopyOpeningAudio: ObservableObject {
    @Published private(set) var playing = false
    @Published private(set) var message: String?
    private var player: AVAudioPlayer?
    private let owner = UUID()
    private var generation: Task<Void,Never>?
    private var generationID = UUID()
    func play(story: CanopyStory, voice: CanopyYawnVoice? = nil) {
        stop()
        guard !AudioCoordinator.shared.recording, WhiteNoisePlayer.shared.deadline == nil else {
            message = "正在录音或播放助眠声音，开场音暂不播放。"; return
        }
        message = nil; playing = true
        let voice = voice ?? CanopyYawnVoice(rawValue: UserDefaults.standard.string(forKey: "canopyYawnVoice") ?? "") ?? .adultFemale
        let requestID = generationID
        generation = Task {
            let data = await Task.detached(priority: .utility) { CanopyOpeningTone.waveData(story: story, voice: voice) }.value
            guard !Task.isCancelled, generationID == requestID else { return }
            guard WhiteNoisePlayer.shared.deadline == nil, AudioCoordinator.shared.beginPlayback(owner: owner) else { playing = false; message = "声音暂不可用"; return }
            AudioCoordinator.shared.stopPlayback = { [weak audio = self] in audio?.stop() }
            do {
                player = try AVAudioPlayer(data: data); player?.volume = 0.42
                guard player?.play() == true else { throw CocoaError(.fileReadUnknown) }
                try await Task.sleep(for: .seconds(10))
            } catch { }
            if generationID == requestID { stop() }
        }
    }
    func stop() { generationID = UUID(); generation?.cancel(); generation = nil; player?.stop(); player = nil; playing = false; AudioCoordinator.shared.endPlayback(owner: owner) }
}

struct CanopyOpeningView: View {
    let needsOnboarding: Bool
    let finish: (String?) -> Void
    @AppStorage("canopyStory") private var storyID = "breathing"
    @AppStorage("canopyPreferredSound") private var sound = 0
    @AppStorage("canopyOpeningSoundEnabled") private var openingSound = true
    @AppStorage("canopyYawnVoice") private var yawnVoice = CanopyYawnVoice.adultFemale.rawValue
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.canopyForceStill) private var forceStill
    private var reduceMotion: Bool { systemReduceMotion || forceStill }
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var audio = CanopyOpeningAudio()
    @State private var step = -1
    @State private var start = Date.now
    private var story: CanopyStory { CanopyStory(rawValue: storyID) ?? .breathing }
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 20) {
                    HStack {
                        Menu {
                            ForEach(CanopyStory.allCases) { item in Button(item.title) { audio.stop(); step = -1; storyID = item.id; start = .now } }
                        } label: { Label(story.title, systemImage: "square.stack.fill").font(.subheadline).frame(minHeight: 44) }.accessibilityIdentifier("canopyStoryPicker")
                        Spacer()
                        Button("跳过") { audio.stop(); finish(nil) }.frame(minWidth: 44,minHeight: 44).accessibilityIdentifier("skipOpening")
                    }
                    Spacer(minLength: 0)
                    if step < 0 {
                        CanopyStoryScene(story: story,start: start).frame(height: min(350,geometry.size.height*0.46))
                            .id(storyID)
                    } else if step == 0 {
                        CanopyBlockIcon(kind: 2).frame(width: 150,height: 150).padding(.vertical,36)
                    } else if step == 1 {
                        CanopyBlockIcon(kind: 3).frame(width: 100,height: 100).padding(.top,12)
                    }
                    VStack(spacing: 10) {
                        Text("桐深睡眠").font(.largeTitle.weight(.semibold)).foregroundStyle(SleepPalette.ink)
                        Text(step == 1 ? "选一份今晚的声音" : step == 2 ? "你今天，想从哪里开始？" : "让每个夜晚，都被温柔接住")
                            .font(.headline).foregroundStyle(SleepPalette.muted).multilineTextAlignment(.center)
                    }
                    if step >= 0 {
                        HStack(spacing: 8) { ForEach(0..<3) { i in Capsule().fill(i == step ? SleepPalette.teal : SleepPalette.line).frame(width: i == step ? 28 : 8,height: 5) } }.padding(8).accessibilityLabel("引导第 \(step+1) 步，共 3 步")
                        if step == 0 {
                            Text("每天留一点时间，认识睡眠，也放松自己。")
                                .foregroundStyle(SleepPalette.muted).multilineTextAlignment(.center)
                        } else if step == 1 {
                            VStack(spacing: 10) {
                                ForEach([0,18,19],id: \.self) { id in
                                    Button { sound = id } label: {
                                        HStack { CanopyBlockIcon(kind: id).frame(width: 36,height: 36); Text(GroveNoise.library[id].title); Spacer(); Image(systemName: sound == id ? "checkmark.circle.fill" : "circle") }.frame(maxWidth: .infinity)
                                    }.buttonStyle(GroveButtonStyle(.secondary)).accessibilityIdentifier("canopySound-\(id)")
                                }
                            }
                        } else {
                            VStack(spacing: 12) {
                                purpose("了解睡眠",route: "classroom",kind: 1)
                                purpose("改善睡眠",route: "relax",kind: 3)
                                purpose("睡眠自测",route: "assessment",kind: 2)
                            }.accessibilityElement(children: .contain).accessibilityIdentifier("openingPurposes")
                        }
                        if step < 2 { Button("继续") { withAnimation(.easeOut(duration: 0.25)) { step += 1 } }.buttonStyle(GroveButtonStyle(.primary)).accessibilityIdentifier("canopyOnboardNext") }
                    }
                    Spacer(minLength: 12)
                    HStack {
                        Button { openingSound.toggle() } label: {
                            Label(openingSound ? "关闭开场音" : "轻听开场音",systemImage: openingSound ? "speaker.slash" : "speaker.wave.2")
                        }.font(.caption).frame(minHeight: 44).accessibilityIdentifier("openingAudioToggle")
                            .accessibilityValue(openingSound ? "已开启" : "已关闭")
                        Spacer()
                        if step < 0 { Button("进入") { advance() }.frame(minHeight: 44).accessibilityIdentifier("canopyEnter") }
                    }
                    if let message = audio.message { Text(message).font(.caption).foregroundStyle(SleepPalette.muted) }
                }.padding(24).frame(maxWidth: 560).frame(maxWidth: .infinity,minHeight: geometry.size.height)
            }.background { CanopyBackdrop() }
        }.foregroundStyle(SleepPalette.ink).accessibilityIdentifier("groveOpening")
            .task(id: "\(storyID)|\(scenePhase)") {
                guard step < 0, scenePhase == .active else { return }; start = .now
                do { try await Task.sleep(for: .seconds(reduceMotion ? 0.35 : story.duration)) } catch { return }
                guard !Task.isCancelled, step < 0 else { return }; advance()
            }.onChange(of: scenePhase) { _, phase in if phase != .active { audio.stop() } }
            .task(id: "\(storyID)|\(scenePhase)|\(openingSound)|\(yawnVoice)") {
                guard scenePhase == .active, openingSound else { audio.stop(); return }
                audio.play(story: story)
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in audio.stop() }
            .onDisappear { audio.stop() }
    }
    private func advance() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { step = needsOnboarding ? 0 : 2 }
    }
    private func purpose(_ title: String, route: String, kind: Int) -> some View {
        Button { audio.stop(); finish(route) } label: {
            HStack { CanopyBlockIcon(kind: kind).frame(width: 36,height: 36); Text(title); Spacer(); Image(systemName: "arrow.right") }
        }.buttonStyle(GroveButtonStyle(.secondary))
    }
}
