import SwiftUI
import AVFoundation
import MediaPlayer
import Combine
import SwiftData

@MainActor final class AudioCoordinator {
    static let shared = AudioCoordinator()
    var recording = false
    var stopPlayback: (() -> Void)?
    private var playbackOwner: UUID?
    func ownsPlayback(_ owner: UUID) -> Bool { playbackOwner == owner && !recording }
    func beginPlayback(owner: UUID) -> Bool {
        guard !recording else { return false }
        let stop = stopPlayback; stopPlayback = nil; stop?()
        do { try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default); try AVAudioSession.sharedInstance().setActive(true); playbackOwner = owner; return true }
        catch { return false }
    }
    func endPlayback(owner: UUID) {
        guard playbackOwner == owner else { return }
        playbackOwner = nil; stopPlayback = nil
        if !recording { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }
    func beginRecording() { let stop = stopPlayback; stopPlayback = nil; stop?(); playbackOwner = nil; recording = true }
    func endRecording() { recording = false }
}

enum BreathingCycle {
    static func phase(elapsed: TimeInterval) -> (title: String, remaining: Int, expanded: Bool) {
        let second = max(0, Int(elapsed)) % 19
        if second < 4 { return ("吸气", 4 - second, true) }
        if second < 11 { return ("屏息", 11 - second, true) }
        return ("呼气", 19 - second, false)
    }
}
enum AudioCountdown {
    static func gain(remaining: TimeInterval) -> Float { Float(max(0, min(1, remaining / 10))) }
}
struct BreathingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var cue = BreathingCuePlayer()
    @State private var running = false
    @State private var preparing = false
    @State private var elapsed: TimeInterval = 0
    @State private var lastTick = Date.now
    @State private var cycles = 16
    @State private var completed = false
    @State private var help: MetricHelp?
    @AppStorage("breathingCueEnabled") private var cues = true
    @AppStorage("breathingVoiceEnabled") private var voice = true
    private var phaseIndex: Int { let second = max(0, Int(elapsed)) % 19; return second < 4 ? 0 : second < 11 ? 1 : 2 }
    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !running)) { context in
            let phase = BreathingCycle.phase(elapsed: elapsed)
            ScrollView { VStack(spacing: 28) {
                GroveSectionBanner(title: "把呼吸，慢慢交给自己", subtitle: preparing ? "听完开场语，再一起吸气" : "跟随声音，也跟随自己的节奏", symbol: "wind", color: .lavender)
                Picker("练习轮数", selection: $cycles) {
                    Text("4 轮").tag(4); Text("8 轮").tag(8); Text("16 轮 · 约 5 分钟").tag(16)
                }.pickerStyle(.segmented).disabled(running || preparing).accessibilityIdentifier("breathingCycles")
                ZStack {
                    ForEach(0..<3) { index in
                        Circle().stroke(SleepPalette.teal.opacity(0.04 + Double(index) * 0.025), lineWidth: 1)
                            .padding(CGFloat(index) * 14)
                    }
                    Circle().stroke(GroveColor.coral.tint.opacity(0.25), lineWidth: 20)
                    Circle().fill(GroveColor.lavender.wash).scaleEffect(phase.expanded ? 0.95 : 0.62)
                        .animation(reduceMotion ? nil : .easeInOut(duration: phase.expanded ? 4 : 8), value: phase.expanded)
                    VStack {
                        Text(completed ? "已完成" : preparing ? "准备" : phase.title).font(.largeTitle.bold())
                        Text(completed ? "好好休息" : preparing ? "放松肩膀" : "\(phase.remaining)").font(.title.monospacedDigit())
                    }
                }.frame(width: 230, height: 230).accessibilityElement(children: .combine)
                ProgressView(value: elapsed, total: Double(cycles * 19)).tint(GroveColor.lavender.tint)
                    .accessibilityLabel("练习进度").frame(maxWidth: 300)
                AnyLayout(typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 18))) {
                    Label("吸气 4秒", systemImage: "arrow.up")
                    Label("屏息 7秒", systemImage: "pause")
                    Label("呼气 8秒", systemImage: "arrow.down")
                }.font(.caption).foregroundStyle(SleepPalette.muted)
                HStack {
                    Button {
                        if running || preparing { running = false; preparing = false; cue.stop() }
                        else {
                            if completed { elapsed = 0; completed = false }
                            if elapsed == 0, voice {
                                preparing = true
                                cue.introduction { guard preparing else { return }; preparing = false; startClock() }
                            } else { startClock() }
                        }
                    } label: { Label(running || preparing ? "暂停" : "开始", systemImage: running || preparing ? "pause.fill" : "play.fill").padding(.vertical, 8) }.buttonStyle(GroveButtonStyle(.primary, color: GroveColor.lavender.tint))
                    Button { running = false; preparing = false; elapsed = 0; completed = false; cue.stop() } label: { Label("结束", systemImage: "stop.fill").padding(.vertical, 8) }.buttonStyle(GroveButtonStyle(.secondary))
                }
                Toggle("轻声语音引导", isOn: $voice).frame(maxWidth: 300)
                Toggle("阶段提示音", isOn: $cues).frame(maxWidth: 300)
                HStack {
                    Image(systemName: "speaker.wave.1")
                    Slider(value: $cue.volume, in: 0.1...1).accessibilityLabel("提示音音量")
                    Button { cue.play(phase: phaseIndex) } label: { Image(systemName: "speaker.wave.2.fill").frame(width: 44, height: 44) }
                        .accessibilityLabel("试听轻柔提示音").accessibilityIdentifier("previewBreathingCue")
                }.frame(maxWidth: 350)
                if let message = cue.message { Text(message).font(.caption).foregroundStyle(SleepPalette.rose) }
                HStack {
                    Text("量力而行，不适时停止").font(.caption).foregroundStyle(SleepPalette.muted)
                    Button {
                    help = MetricHelp(title: "呼吸与声音引导", body: "吸气 4 秒、屏息 7 秒、呼气 8 秒。每轮 19 秒，可选 4、8 或 16 轮，结束后自动停止。量力而行，不适时随时结束并恢复自然呼吸。\n\n开场语结束后开始计时，阶段语音与屏幕同步切换。听不到时请检查媒体音量和耳机连接。录音或音乐播放期间不播放引导。\n\n" + cue.voiceDescription)
                    } label: { Image(systemName: "info.circle").frame(width: 44, height: 44) }.accessibilityLabel("呼吸与女声设置说明")
                }
                Spacer(minLength: 0)
                }.padding(24).padding(.top, 30).frame(maxWidth: .infinity) }.background { CanopyBackdrop() }
                .onChange(of: context.date) { _, now in
                    if running {
                        elapsed = min(Double(cycles * 19), elapsed + max(0, now.timeIntervalSince(lastTick)))
                        if elapsed >= Double(cycles * 19) { running = false; completed = true; cue.stop() }
                    }
                    lastTick = now
                }
                .onChange(of: phase.title) { _, _ in
                    if running { cue.play(phase: phaseIndex, tone: cues, voice: voice) }
                }
        }.navigationTitle("4-7-8 呼吸").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
            .sheet(item: $help) { MetricHelpSheet(help: $0) }
            .onChange(of: cycles) { _, _ in elapsed = 0; completed = false }
            .onChange(of: cues) { _, _ in if running { cue.play(phase: phaseIndex, tone: cues, voice: voice) } }
            .onChange(of: voice) { _, _ in preparing = false; if running { cue.play(phase: phaseIndex, tone: cues, voice: voice) } else { cue.stop() } }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in running = false; preparing = false; cue.stop() }
            .onChange(of: scenePhase) { _, phase in if phase != .active { running = false; preparing = false; cue.stop() } else { cue.refreshVoice() } }
            .onDisappear { running = false; preparing = false; cue.stop() }
    }
    private func startClock() { lastTick = .now; running = true; cue.play(phase: phaseIndex, tone: cues, voice: voice) }
}

@MainActor final class WhiteNoisePlayer: ObservableObject {
    static let shared = WhiteNoisePlayer()
    weak var scanner: RingScanner?
    @Published var smartStop = UserDefaults.standard.bool(forKey: "smartSleepStop") {
        didSet {
            UserDefaults.standard.set(smartStop, forKey: "smartSleepStop")
            if !smartStop { resetWatch(); if playing { applyVolume() } }
        }
    }
    @Published private(set) var sleepEvidence: SmartSleepStop.Evidence?
    private var smartGain: Float = 1
    @Published private(set) var playing = false
    @Published private(set) var message: String?
    @Published var volume: Float = 0.35 { didSet { applyVolume() } }
    @Published private(set) var deadline: Date?
    @Published private(set) var loading = false
    @Published private(set) var sound = GroveNoise.library[0]
    private let owner = UUID()
    private var player: AVAudioPlayer?
    private var task: Task<Void, Never>?
    private var rendering: Task<Void, Error>?
    private var operation = UUID()
    private var interruption: NSObjectProtocol?
    private init() {
        MPRemoteCommandCenter.shared().playCommand.addTarget { [weak self] _ in Task { @MainActor in self?.resume() }; return .success }
        MPRemoteCommandCenter.shared().pauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.pause() }; return .success }
        interruption = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.pause() } }
    }
    func start(minutes: Int, sound next: GroveNoise = GroveNoise.library[0]) async {
        stop()
        let request = UUID(); operation = request
        loading = true; defer { if operation == request { loading = false } }
        message = nil
        guard AudioCoordinator.shared.beginPlayback(owner: owner) else { message = "手机正在监测或音频不可用，请结束监测后再播放。"; return }
        AudioCoordinator.shared.stopPlayback = { [weak self] in self?.stop() }
        do {
            if next.id < 22 {
                guard let url = next.recording?.resourceURL else { throw CocoaError(.fileNoSuchFile) }
                player = try AVAudioPlayer(contentsOf: url)
                player?.numberOfLoops = -1
                sound = next
            } else if player == nil || sound != next {
                // Only the original pink/brown noise presets need offline synthesis.
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("sleepgrove-noise-\(request).wav")
                defer { try? FileManager.default.removeItem(at: url) }
                let job = Task.detached(priority: .utility) { try Self.render(next, to: url) }
                rendering = job
                try await job.value
                guard operation == request, !Task.isCancelled, AudioCoordinator.shared.ownsPlayback(owner) else { return }
                rendering = nil
                player = try AVAudioPlayer(data: Data(contentsOf: url)); player?.numberOfLoops = -1
                sound = next
            }
            guard AudioCoordinator.shared.ownsPlayback(owner) else { message = "音频任务已切换，未开始播放。"; return }
            AudioCoordinator.shared.stopPlayback = { [weak self] in self?.stop() }
            deadline = .now.addingTimeInterval(Double(minutes) * 60)
            guard resume() else { stop(); message = "声音未能开始播放，请重试。"; return }
            task?.cancel()
            task = Task { [weak self] in
                while !Task.isCancelled {
                    guard let self, let end = self.deadline else { return }
                    let remaining = end.timeIntervalSinceNow
                    if remaining <= 0 { self.stop(); return }
                    if self.playing {
                        if self.smartStop {
                            let now = Date.now
                            let watch = self.scanner?.playbackSleep(at: now)
                            if self.sleepEvidence != watch?.evidence { self.sleepEvidence = watch?.evidence }
                            self.smartGain = watch?.gain(at: now) ?? 1
                            if self.smartGain <= 0 { self.stop(); return }
                        }
                        self.applyVolume()
                    }
                    try? await Task.sleep(for: .seconds(1))
                }
            }
        } catch {
            guard operation == request else { return }
            stop(); message = "暂时无法播放声音，请稍后重试。"
        }
    }
    @discardableResult func resume() -> Bool {
        guard AudioCoordinator.shared.ownsPlayback(owner), let player, deadline.map({ $0 > .now }) ?? false else { return false }
        do { try AVAudioSession.sharedInstance().setCategory(.playback); try AVAudioSession.sharedInstance().setActive(true) }
        catch { message = "音频暂不可用，请稍后再试。"; return false }
        player.volume = 0; playing = player.play()
        if playing { player.setVolume(targetVolume, fadeDuration: 1.2) }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [MPMediaItemPropertyTitle: "晚上好 · " + sound.title, MPNowPlayingInfoPropertyPlaybackRate: playing ? 1 : 0]
        return playing
    }
    private var targetVolume: Float {
        volume * min(smartGain, AudioCountdown.gain(remaining: deadline?.timeIntervalSinceNow ?? 0))
    }
    private func resetWatch() {
        scanner?.stopPlaybackWatch()
        smartGain = 1
        sleepEvidence = nil
    }
    private func applyVolume() { player?.setVolume(targetVolume, fadeDuration: 0.25) }
    func pause() {
        resetWatch()
        player?.pause()
        playing = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPNowPlayingInfoPropertyPlaybackRate] = 0
    }
    func stop() {
        resetWatch()
        operation = UUID()
        loading = false
        rendering?.cancel()
        rendering = nil
        task?.cancel()
        task = nil
        player?.stop()
        playing = false
        deadline = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        AudioCoordinator.shared.endPlayback(owner: owner)
    }
    nonisolated private static func render(_ sound: GroveNoise, to url: URL) throws {
        let rate = 22050.0, samples = sound.samples()
        try Task.checkCancellation()
        guard !samples.isEmpty else { throw CocoaError(.fileWriteUnknown) }
        let count = samples.count
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count))!
        buffer.frameLength = AVAudioFrameCount(count)
        // Match the quieter mastered recordings instead of doubling loudness on noise selection.
        for i in 0..<count { buffer.floatChannelData![0][i] = samples[i] * 0.5 }
        let file = try AVAudioFile(forWriting: url, settings: format.settings); try file.write(from: buffer)
    }
}
struct WhiteNoiseView: View {
    var initialNeed: SleepSoundNeed? = nil
    @EnvironmentObject private var scanner: RingScanner
    @StateObject private var audio = WhiteNoisePlayer.shared
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("noiseTimerMinutes") private var minutes = 30
    @State private var selection = 0
    @State private var category: GroveNoise.Category?
    @State private var need: SleepSoundNeed?
    @State private var help: MetricHelp?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                controls
                HStack {
                    Text("选一段，慢慢入夜").font(.title2.bold())
                    Spacer(minLength: 0)
                    Button {
                        help = MetricHelp(title: "音乐与自然声", body: "轻缓纯音乐、真实自然录音，以及柔和粉噪与棕噪。按个人感受选择即可，不作为疗效推荐。\n\n首次定时为 30 分钟，之后记住上次选择的时长。换曲会重新计时，开始手机录音会自动停止音乐。请保持舒适音量。")
                    } label: { Image(systemName: "info.circle").frame(width: 44, height: 44) }.accessibilityLabel("声音与定时说明")
                }
                Picker("声音分类", selection: $category) {
                    Text("全部 24").tag(Optional<GroveNoise.Category>.none)
                    ForEach(GroveNoise.Category.allCases, id: \.self) { item in Text(item.title).tag(Optional(item)) }
                }.pickerStyle(.segmented).accessibilityIdentifier("soundCategory")
                ScrollView(.horizontal,showsIndicators: false) {
                    HStack(spacing: 10) {
                        Button("全部声音") { need = nil; category = nil }.buttonStyle(GroveButtonStyle(.secondary)).accessibilityIdentifier("soundNeed-all")
                        ForEach(SleepSoundNeed.allCases) { item in
                            Button { need = need == item ? nil : item; category = nil } label: {
                                HStack { Text(item.title); if need == item { Image(systemName: "checkmark") } }
                            }.buttonStyle(GroveButtonStyle(.secondary)).accessibilityIdentifier("soundFilter-" + item.id)
                                .accessibilityValue(need == item ? "已选择" : "未选择")
                        }
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .top), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 16) {
                    ForEach(GroveNoise.library.filter { (category == nil || $0.category == category) && (need == nil || need!.soundIDs.contains($0.id)) }) { sound in
                        Button {
                            selection = sound.id
                            Task { await audio.start(minutes: minutes, sound: sound) }
                        } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                NoiseArtwork(sound: sound).aspectRatio(1.35,contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 16))
                                HStack(alignment: .top) {
                                    Text(sound.title).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                    Image(systemName: selection == sound.id && audio.playing ? "speaker.wave.2.fill" : "play.circle")
                                }
                            }.foregroundStyle(SleepPalette.ink).padding(10)
                                .background(selection == sound.id ? GroveColor.allCases[sound.id % 5].wash : SleepPalette.surface, in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(selection == sound.id ? GroveColor.allCases[sound.id % 5].tint : .clear, lineWidth: 2))
                        }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("noise-\(sound.id)")
                            .accessibilityLabel(sound.title + "，点按播放")
                    }
                }.accessibilityIdentifier("groveNoiseSelection")
            }.padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }.background { CanopyBackdrop() }.navigationTitle("音乐与白噪音").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
            .onAppear { if audio.deadline != nil { selection = audio.sound.id } }
            .task(id: initialNeed) { need = initialNeed; category = nil }
            .onChange(of: category) { _, value in if value != nil { need = nil } }
            .sheet(item: $help) { MetricHelpSheet(help: $0) }
    }
    private var controls: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "waveform.circle.fill").font(.largeTitle).foregroundStyle(GroveColor.lavender.tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(GroveNoise.library[selection].title).font(.headline)
                    Text(audio.loading ? "正在准备声音…" : audio.playing ? "正在陪伴你" : "留一点安静给自己").font(.caption).foregroundStyle(SleepPalette.muted)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 20) {
                Button { if audio.playing { audio.pause() } else if audio.deadline != nil { audio.resume() } else { Task { await audio.start(minutes: minutes, sound: GroveNoise.library[selection]) } } } label: {
                    Label(audio.playing ? "暂停" : "播放", systemImage: audio.playing ? "pause.fill" : "play.fill").frame(minHeight: 32)
                }.buttonStyle(GroveButtonStyle(.primary, color: GroveColor.lavender.tint)).disabled(audio.loading).accessibilityIdentifier("noisePlayPause")
                Button { audio.stop() } label: { Label("停止", systemImage: "stop.fill").frame(minHeight: 32) }.buttonStyle(GroveButtonStyle(.secondary)).accessibilityIdentifier("noiseStop")
            }
            HStack { Image(systemName: "speaker.wave.1"); Slider(value: $audio.volume, in: 0...1).accessibilityLabel("音量"); Image(systemName: "speaker.wave.3") }.tint(GroveColor.coral.tint)
            Picker(selection: $minutes) { ForEach([5,15,30,45,60,90], id: \.self) { Text("\($0) 分钟").tag($0) } } label: { Label("定时停播", systemImage: "timer") }
                .pickerStyle(.menu).disabled(audio.deadline != nil).accessibilityIdentifier("noiseTimer")
            if let end = audio.deadline {
                Label((audio.smartStop ? "最晚 " : "") + end.formatted(date: .omitted, time: .shortened) + " 停止", systemImage: "timer")
                    .font(.caption).foregroundStyle(SleepPalette.muted)
            }
            Divider()
            HStack(spacing: 8) {
                Toggle(isOn: $audio.smartStop) {
                    Label("智能入睡停播", systemImage: "moon.zzz.fill").font(.subheadline.weight(.semibold))
                }.tint(SleepPalette.teal).accessibilityIdentifier("smartSleepStop")
                Button {
                    help = MetricHelp(title: "智能入睡停播", body: "播放时读取 HK50 或 HK90 的本次睡眠分期。连续睡眠满 5 分钟后，声音在 3 分钟内渐弱停止。\n\n分期未更新时，仅在手环持续报告睡眠体动且心率下降并趋稳时辅助推测入睡。推测可能有误，不写入睡眠报告。\n\n手环断开或未收到有效睡眠信号时，按原定时停止。部分手环会在醒后才提供分期。")
                } label: {
                    Image(systemName: "info.circle").frame(width: 44, height: 44)
                }.accessibilityLabel("智能入睡停播说明")
            }
            if audio.smartStop {
                Text(smartStatus).font(.caption).foregroundStyle(SleepPalette.muted)
                    .accessibilityIdentifier("smartSleepStatus")
            }
            if let message = audio.message { Text(message).font(.caption).foregroundStyle(SleepPalette.rose) }
        }.groveWash(.lavender)
    }

    private var smartStatus: String {
        guard scanner.hkBandKey != nil else { return "未连接 HK50 / HK90，按定时停止" }
        if !audio.playing { return scanner.hkModel + " 已连接" }
        switch audio.sleepEvidence {
        case .stages: return "手环已记录睡眠，声音渐弱中"
        case .estimated: return "推测已入睡，声音渐弱中"
        case nil: return scanner.hkModel + " · 等待睡眠信号，定时仍有效"
        }
    }
}

struct GoodnightView: View {
    @EnvironmentObject private var content: ContentStore
    @EnvironmentObject private var history: PSQIHistory
    @EnvironmentObject private var scanner: RingScanner
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var reminders = ReminderService.shared
    @Query(sort: \SleepRecord.end, order: .reverse) private var records: [SleepRecord]
    @AppStorage("sleepGoalHours") private var goal = 8.0
    @AppStorage("bedtimeMinute") private var bedtime = 1320
    @AppStorage("wakeMinute") private var wake = 420
    @AppStorage("goodnightSnoozeMinutes") private var reminderMinutes = 30
    @State private var help: MetricHelp?
    @State private var reminderNotice: String?
    @State private var scheduling = false
    var body: some View {
        let advice = NightlySleepPolicy.advice(records: records, assessment: history.entries.first, goal: goal)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                reminderPanel
                HeadphoneConnectionEntry()
                if scanner.connectedName == nil {
                    HStack(spacing: 14) {
                        Image(systemName: "applewatch").font(.system(size: 34)).foregroundStyle(SleepPalette.rem)
                            .frame(width: 60, height: 64)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("睡前，记得连接手环").font(.headline)
                            Text("连接后同步设备记录").font(.caption).foregroundStyle(SleepPalette.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    NavigationLink { MonitoringView(mode: .wearable) } label: {
                        Label("连接手环", systemImage: "link").frame(maxWidth: .infinity)
                    }.buttonStyle(GroveButtonStyle(.secondary)).accessibilityIdentifier("goodnightConnectBand")
                }
                HStack(alignment: .top) {
                    Text(advice.title).font(.title2.bold())
                    Spacer(minLength: 4)
                    Button { help = .init(title: "为什么给我这个建议？", body: advice.reason) } label: { Image(systemName: "info.circle").frame(width: 44, height: 44) }.accessibilityLabel("晚安卡建议说明")
                }
                NavigationLink { ReminderSettingsView() } label: {
                    HStack(spacing: 16) {
                        SleepScheduleArt(bedtime: bedtime, wake: wake).frame(width: 76, height: 76)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(NightlySleepPolicy.clock(bedtime) + " → " + NightlySleepPolicy.clock(wake)).font(.title3.monospacedDigit())
                            Text("我的作息计划").font(.caption).foregroundStyle(SleepPalette.muted)
                        }
                        Spacer(); Image(systemName: "chevron.right")
                    }.foregroundStyle(SleepPalette.ink)
                }.buttonStyle(GrovePressStyle())
                NavigationLink { NightlyPracticeDestination(practice: advice.practice) } label: {
                    Label(advice.practice.title, systemImage: advice.practice.symbol).frame(maxWidth: .infinity).padding(.vertical, 6)
                }.buttonStyle(GroveButtonStyle(.primary)).accessibilityIdentifier("goodnightPractice")
                NavigationLink { WhiteNoiseView() } label: {
                    Label("音乐与白噪音", systemImage: "music.note").frame(maxWidth: .infinity, minHeight: 32)
                }.buttonStyle(GroveButtonStyle(.secondary)).accessibilityIdentifier("goodnightMusic")
                NavigationLink { SleepEveningGuide() } label: {
                    Label("睡前小习惯", systemImage: "sparkles").frame(maxWidth: .infinity, minHeight: 32)
                }.buttonStyle(GroveButtonStyle(.secondary)).accessibilityIdentifier("goodnightHabits")
                NavigationLink { MonitoringView(mode: .phone) } label: {
                    Label("开始监测我的睡眠", systemImage: "iphone").frame(maxWidth: .infinity)
                }.buttonStyle(GroveButtonStyle(.secondary)).accessibilityIdentifier("goodnightMonitor")
                if let item = content.items.first(where: { $0.kind == "goodnight" }) {
                    DisclosureGroup("今晚寄语") { Text(item.body).font(.body).lineSpacing(6) }
                }
            }.padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }.background { CanopyBackdrop() }.navigationTitle("今晚晚安卡").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { cancelReminder(); dismiss() }.accessibilityIdentifier("goodnightDismiss")
                }
            }
            .sheet(item: $help) { MetricHelpSheet(help: $0) }
            .onAppear { if !SleepReminderContent.snoozeMinutes.contains(reminderMinutes) { reminderMinutes = 30 } }
            .task { await reminders.refreshSnooze() }
            .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await reminders.refreshSnooze() } } }
    }
    private var reminderPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("准备睡觉提醒", systemImage: "bell.badge.fill").font(.headline)
            Picker("多久后提醒", selection: $reminderMinutes) {
                ForEach(SleepReminderContent.snoozeMinutes, id: \.self) { Text("\($0) 分钟").tag($0) }
            }.pickerStyle(.menu).accessibilityIdentifier("goodnightReminderDuration")
            Button {
                scheduling = true
                let minutes = reminderMinutes, needsBand = scanner.connectedName == nil
                Task { reminderNotice = await reminders.remind(afterMinutes: minutes, needsBand: needsBand); scheduling = false }
            } label: {
                Label(scheduling ? "正在设置…" : "\(reminderMinutes)分钟后提醒我", systemImage: "bell.badge")
                    .frame(maxWidth: .infinity, minHeight: 32)
            }.buttonStyle(GroveButtonStyle(.secondary)).disabled(scheduling).accessibilityIdentifier("goodnightSnooze")
            if let date = reminders.snoozeAt {
                Label(date.formatted(date: .omitted, time: .shortened) + " 提醒", systemImage: "clock")
                    .font(.caption).foregroundStyle(SleepPalette.muted)
            }
            Button(action: cancelReminder) {
                Label("取消本次提醒", systemImage: "bell.slash").frame(maxWidth: .infinity, minHeight: 32)
            }.buttonStyle(GroveButtonStyle(.secondary)).accessibilityIdentifier("goodnightCancelReminder")
            if let reminderNotice { Text(reminderNotice).font(.caption).foregroundStyle(SleepPalette.muted).accessibilityIdentifier("goodnightReminderNotice") }
        }.padding(18).background { CanopyCardSurface(tint: SleepPalette.rem) }
            .accessibilityElement(children: .contain).accessibilityIdentifier("goodnightReminderPanel")
    }
    private func cancelReminder() {
        reminders.cancelSnooze()
        reminderNotice = "已取消本次提醒"
    }
}
