import SwiftUI
import SwiftData
import Charts

struct MonitoringView: View {
    @EnvironmentObject private var phone: PhoneSleepMonitor
    @EnvironmentObject private var scanner: RingScanner
    @EnvironmentObject private var vitals: WearableVitalsStore
    @EnvironmentObject private var encryptedBand: EncryptedBandStore
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var records: [SleepRecord]
    // Keep the SDK client alive when this module is dismissed during a read.
    @EnvironmentObject private var ring: VeepooRingClient
    @AppStorage("phoneTrackingEnabled") private var trackingEnabled = false
    enum Mode { case phone, wearable }
    let mode: Mode?
    @State private var showPreview = false
    @State private var showDiscard = false
    @State private var message: String?
    @State private var showsLocalData = false
    @State private var showsVitals = false
    @State private var showsDiagnostics = false
    @State private var showsValidation = false
    @State private var showsWearableReport = false
    @AppStorage("saveCandidateVoice") private var saveVoice = false
    @State private var confirmsVoice = false

    init(mode: Mode? = nil) {
        #if DEBUG
        self.mode = mode ?? (ProcessInfo.processInfo.arguments.contains("-preview-wearable") ? .wearable : nil)
        #else
        self.mode = mode
        #endif
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if mode == nil {
                    monitoringModeCards
                    Button { showsLocalData = true } label: {
                        HStack {
                            Label("本地数据与睡眠目标", systemImage: "externaldrive")
                            Spacer()
                            Text("\(records.count) 条").foregroundStyle(SleepPalette.muted)
                            Image(systemName: "chevron.right")
                        }.font(.system(size: 13)).padding(.vertical, 10).contentShape(Rectangle())
                    }.accessibilityIdentifier("localData")
                } else if mode == .phone {
                    Toggle("保存候选语音片段", isOn: Binding(get: { saveVoice }, set: { if $0 { confirmsVoice = true } else { saveVoice = false } })).disabled(phone.isRecording)
                    NavigationLink { NightAudioLibraryView() } label: { Label("候选语音与存储", systemImage: "waveform") }
                    phonePanel; phoneGuide; differences
                } else {
                    wearablePanel; differences
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
                .padding(22).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
            .background { CanopyBackdrop() }.foregroundStyle(SleepPalette.ink)
            .navigationTitle(mode == .phone ? "手机监测" : mode == .wearable ? "设备监测" : "监测与设备")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .navigationDestination(isPresented: $showsLocalData) { LocalDataView() }
            .navigationDestination(isPresented: $showsVitals) {
                WearableVitalsView(preferredDevice: scanner.kb09Key ?? scanner.qcBandDeviceKey ?? (scanner.wearableProbeAvailable ? scanner.wearable.report?.deviceKey : nil),
                                   preferredName: currentHistoryKey == nil ? nil : scanner.connectedName)
            }
            .sheet(isPresented: $showsValidation) { DeviceValidationView(store: ring.validation) }
            .sheet(isPresented: $showsWearableReport) { WearableProbeView(client: scanner.wearable) }
            .sheet(isPresented: $showPreview) {
                NavigationStack {
                    ScrollView {
                        PhoneReportView(night: .preview(start: Calendar.current.startOfDay(for: .now).addingTimeInterval(-3600)), isPreview: true)
                            .padding(22)
                    }.background { CanopyBackdrop() }.navigationTitle("手机报告示例").navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { showPreview = false } } }
                }
            }
            .alert("睡眠监测", isPresented: Binding(get: { message != nil || phone.error != nil }, set: { if !$0 { clearMessage() } })) {
                Button("知道了", role: .cancel) { clearMessage() }
            } message: { Text(message ?? phone.error ?? "") }
            .confirmationDialog("舍弃本次采集？", isPresented: $showDiscard, titleVisibility: .visible) {
                Button("舍弃采集", role: .destructive) { phone.discard() }
            }
            .onChange(of: scenePhase) { _, phase in
                if mode == .wearable, phase == .background { scanner.stopKB06Measurement() }
            }
            .onDisappear {
                if mode == .wearable {
                    scanner.stopKB06Measurement()
                    ring.validationEnabled = false
                    scanner.stopScan(userInitiated: false)
                }
            }
            .confirmationDialog("同意本机保存候选语音？", isPresented: $confirmsVoice, titleVisibility: .visible) {
                Button("同意保存") { saveVoice = true }
            } message: { Text("仅在主动开始手机监测后分段录音。候选语音可能来自他人或环境，不保证是梦话；默认保留7天、上限200MB，不自动上传。可随时结束监测并删除音频。") }
            .onChange(of: ring.syncFailure) { _, failure in
                if mode == .wearable, let failure { message = failure }
            }
            .onAppear {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-preview-phone-report") { showPreview = true }
                if ProcessInfo.processInfo.arguments.contains("-preview-local-data") { showsLocalData = true }
                #endif
            }
    }

    private var monitoringModeCards: some View {
        VStack(alignment: .leading, spacing: 12) {
            NavigationLink { MonitoringView(mode: .phone) } label: {
                DeviceEntryLabel(title: "手机监测", subtitle: "麦克风 · 体动", symbol: "iphone", tint: SleepPalette.teal)
            }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("monitorModePhone")
            NavigationLink { MonitoringView(mode: .wearable) } label: {
                DeviceEntryLabel(title: "设备监测", subtitle: "手环", symbol: "applewatch", tint: SleepPalette.deep)
            }.buttonStyle(GrovePressStyle()).accessibilityIdentifier("monitorModeDevice")
            HeadphoneConnectionEntry()
        }
    }


    private var phonePanel: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Label(phone.isRecording ? "正在守候你的睡眠" : "手机睡眠跟踪", systemImage: phone.isRecording ? "record.circle" : "iphone")
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
                Text("本机处理").font(.system(size: 11)).foregroundStyle(SleepPalette.teal)
            }
            HStack(spacing: 24) {
                ZStack {
                    Circle().stroke(SleepPalette.teal.opacity(0.12), lineWidth: 8)
                    if phone.isRecording {
                        Circle().trim(from: 0, to: min(1, Double(phone.elapsedSeconds) / (23 * 3600)))
                            .stroke(SleepPalette.teal, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-90))
                    } else {
                        Circle().stroke(SleepPalette.teal.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [2, 7]))
                    }
                    Image(systemName: phone.isRecording ? "waveform" : "moon.zzz.fill")
                        .font(.system(size: 35)).foregroundStyle(SleepPalette.teal)
                }.frame(width: 102, height: 102).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    if let checkpoint = phone.checkpoint {
                        Text(phone.isRecording ? "正在监测 · 已用时" : "本次监测时长")
                            .font(.system(size: 11)).foregroundStyle(SleepPalette.muted)
                        Text(duration(seconds: phone.elapsedSeconds))
                            .font(.system(size: 29, weight: .semibold, design: .rounded)).monospacedDigit()
                            .accessibilityIdentifier("monitorElapsedTime")
                        Text("\(checkpoint.epochs.count) 个分钟窗口 · \((phone.isRecording ? phone.motionAvailable : checkpoint.epochs.contains { $0.movement != nil }) ? "体动可用" : "体动未采集")")
                            .font(.system(size: 11)).foregroundStyle(SleepPalette.muted)
                    } else {
                        Text("晚安，放松下来").font(.system(size: 19, weight: .semibold))
                        Text("用声音与体动，了解一晚的安静与起伏。")
                            .font(.system(size: 12)).foregroundStyle(SleepPalette.muted).lineSpacing(4)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(phone.status).font(.system(size: 12)).foregroundStyle(SleepPalette.muted)
            if phone.checkpoint == nil {
                Toggle("开启手机睡眠跟踪", isOn: $trackingEnabled).font(.system(size: 14)).tint(SleepPalette.teal)
                Button { Task { await phone.start() } } label: {
                    Label(phone.isStarting ? "正在准备…" : "开始今晚监测", systemImage: "play.fill")
                        .foregroundStyle(trackingEnabled ? SleepPalette.onAccent : SleepPalette.muted)
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                }.buttonStyle(GroveButtonStyle(.primary)).disabled(!trackingEnabled || phone.isStarting).accessibilityIdentifier("startMonitoring")
                Text("睡前开始，醒来后手动结束；最长监测 23 小时。")
                    .font(.system(size: 12)).foregroundStyle(SleepPalette.muted)
            } else if phone.isRecording {
                Label("麦克风信号 \(Int(phone.currentDB)) dBFS", systemImage: "mic.fill").font(.system(size: 12))
                Button { phone.stop() } label: {
                    Label("结束本次监测", systemImage: "stop.fill").foregroundStyle(SleepPalette.onAccent).frame(maxWidth: .infinity).padding(.vertical, 8)
                }.buttonStyle(GroveButtonStyle(.primary)).accessibilityIdentifier("stopMonitoring")
                Text("醒来后点“结束本次监测”，再保存报告。当前显示监测时长，不代表已经睡着；本版不会自动判断你已醒来。")
                    .font(.system(size: 12)).foregroundStyle(SleepPalette.muted).lineSpacing(4)
            } else {
                HStack {
                    Button { savePhone() } label: { Label("保存睡眠报告", systemImage: "checkmark").foregroundStyle(SleepPalette.onAccent).frame(maxWidth: .infinity) }
                        .buttonStyle(GroveButtonStyle(.primary)).accessibilityIdentifier("saveMonitoring")
                    Button { showDiscard = true } label: { Image(systemName: "trash").frame(width: 40, height: 36) }
                        .accessibilityLabel("舍弃采集").tint(.red)
                }
            }
            Text("不录制或保存原始音频。手机不能测量深睡、REM、血氧和心率；入睡与睡眠时长为粗略估算。")
                .font(.system(size: 11)).foregroundStyle(SleepPalette.muted).lineSpacing(4)
        }.padding(.vertical, 20)
        .overlay(alignment: .bottom) { if phone.isStarting { ProgressView().padding(4) } }
    }

    private var phoneGuide: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                SectionHeading(title: "睡前准备", subtitle: "让采集更稳定，也让你睡得安心")
                Spacer()
                Button { showPreview = true } label: { Label("报告示例", systemImage: "chart.xyaxis.line") }
                    .font(.system(size: 11)).accessibilityIdentifier("previewPhoneReport")
            }
            guideRow("1", title: "开启跟踪，并允许麦克风", detail: "打开上方跟踪开关；首次开始时允许麦克风与体动访问。")
            guideRow("2", title: "放在床上，距离身体不超过 50 厘米", detail: "例如枕头旁，保持手机稳定；不要放在枕头下面或用被褥覆盖。")
            guideRow("3", title: "保持充足电量，留意散热", detail: "整夜采集会耗电；需要充电时请保持通风，避免线缆缠绕。")
            guideRow("4", title: "建议让 App 保持前台运行", detail: "采集时屏幕保持唤醒，可调低亮度。锁屏后系统可能限制体动回调；来电、其他录音、切换音频设备或强制退出都可能中断采集。")
            guideRow("5", title: "醒来后结束并保存", detail: "至少连续 15 个安静且有体动信号的分钟窗口后才尝试估算入睡。没有足够信号时，只保留采集时段和声音统计。")
        }
    }

    private var wearablePanel: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 18) {
                Image(systemName: "circle.circle").font(.system(size: 46)).foregroundStyle(SleepPalette.deep)
                VStack(alignment: .leading, spacing: 6) {
                    Text(scanner.connectedName ?? (encryptedBand.isBusy ? encryptedBand.deviceName : nil) ?? (ring.isBusy ? ring.deviceName : nil) ?? "睡眠设备")
                        .font(.system(size: 18, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                    Text(scanner.status)
                        .font(.system(size: 12)).foregroundStyle(SleepPalette.muted)
                }
            }
            if !scanner.wearableChannelDetected && (scanner.connectedName != nil || ring.isBusy || (!scanner.isScanning && scanner.connectingID == nil && ring.deviceName != nil)) {
                DeviceBatteryView(reading: displayedBattery, isCurrent: scanner.connectedName != nil || ring.isBusy,
                                  isReading: scanner.isInspecting || scanner.isReadingQCBand || ring.isBusy,
                                  deviceName: scanner.connectedName ?? ring.deviceName)
            }
            if scanner.veepooChannelDetected || ring.isBusy || (scanner.connectedName == nil && !ring.events.isEmpty) { ringPanel }
            if scanner.wearableProbeAvailable { WearableProbePanel(client: scanner.wearable, connected: scanner.connectedName != nil) }
            if scanner.kb09Key != nil {
                if scanner.isReadingKB09 {
                    HStack {
                        ProgressView()
                        Button("取消并断开") { scanner.disconnect() }
                    }
                } else if scanner.kb09NeedsBinding {
                    Button { scanner.syncKB09(bind: true) } label: {
                        Label("绑定 \(scanner.kbModel) 并同步", systemImage: "link").frame(maxWidth: .infinity)
                    }.buttonStyle(GroveButtonStyle(.primary)).accessibilityIdentifier("bindKB09")
                    Text("请在手环上确认绑定，同时校准设备时间。").font(.caption).foregroundStyle(SleepPalette.muted)
                } else {
                    Button { scanner.syncKB09() } label: {
                        Label("同步数据", systemImage: "arrow.clockwise").frame(maxWidth: .infinity)
                    }.buttonStyle(GroveButtonStyle(.primary)).accessibilityIdentifier("syncKB09")
                        .disabled(scanner.kbBusy)
                    if scanner.kbModel == "KB06" {
                        if scanner.canMeasureKB06 { kb06Measurement }
                        Button { scanner.locateKB06() } label: {
                            Label(scanner.isLocatingKB06 ? "正在查找…" : "查找设备", systemImage: "wave.3.right.circle")
                                .frame(maxWidth: .infinity)
                        }.buttonStyle(GroveButtonStyle(.secondary)).disabled(scanner.kbBusy)
                            .accessibilityIdentifier("locateKB06")
                        if let message = scanner.kb06LocationMessage {
                            Text(message).font(.caption).foregroundStyle(SleepPalette.muted)
                        }
                        if let key = scanner.kb09Key { kb06Monitoring(device: key) }
                    }
                }
                if let summary = scanner.kb09Summary { Text(summary).font(.caption).foregroundStyle(SleepPalette.muted) }
            } else if scanner.canReadQCBand {
                if scanner.canControlHKBand {
                    hkBandPanel
                }
                if let kind = scanner.hkBandMeasuring {
                    ProgressView("正在测量" + kind.title + "，请保持静止")
                    Button("停止测量") { scanner.cancelQCBandRead() }
                } else if scanner.isReadingQCBand {
                    ProgressView("正在同步 \(scanner.hkModel) 数据")
                    Button("取消读取") { scanner.cancelQCBandRead() }
                } else {
                    Button { scanner.syncQCBand() } label: {
                        Label("同步 \(scanner.hkModel) 数据", systemImage: "arrow.clockwise").frame(maxWidth: .infinity)
                    }.buttonStyle(GroveButtonStyle(.primary)).disabled(scanner.isLocatingHKBand).accessibilityIdentifier("sync" + scanner.hkModel)
                }
                if let summary = scanner.qcBandSummary { Text(summary).font(.caption).foregroundStyle(SleepPalette.muted) }
            }
            EncryptedBandPanel()
            if !scanner.canControlHKBand {
                Button { showsVitals = true } label: {
                    HStack {
                        Label("体征记录", systemImage: "heart.text.clipboard")
                        Spacer()
                        let count = currentHistoryKey.map { key in vitals.visibleSamples.filter { $0.device == key }.count } ?? vitals.visibleSamples.count
                        Text("\(count) 条").foregroundStyle(SleepPalette.muted)
                        Image(systemName: "chevron.right")
                    }.font(.system(size: 14)).padding(.vertical, 10)
                }.accessibilityIdentifier("wearableVitals")
                if let value = scanner.liveHeartRate { Label("实时心率 \(value) 次/分", systemImage: "heart.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(.pink) }
            }
            if ring.isBusy {
                Button("取消戒指同步", role: .cancel) { ring.cancelSync() }
            } else if encryptedBand.isBusy || scanner.isHandingOff {
                ProgressView("正在读取设备，请保持 App 打开")
            } else if scanner.connectedName != nil {
                if !scanner.isReadingKB09 { Button("断开设备", role: .destructive) { scanner.disconnect() } }
            } else if scanner.connectingID != nil {
                ProgressView("连接中…")
                Button("取消连接") { scanner.disconnect() }
            } else if scanner.pendingReconnect != nil {
                Button("取消重连") { scanner.stopScan() }
            } else {
                Button { scanner.isScanning ? scanner.stopScan() : scanner.scan() } label: {
                    Label(scanner.isScanning ? "停止搜索" : "搜索蓝牙", systemImage: scanner.isScanning ? "stop.fill" : "magnifyingglass")
                        .foregroundStyle(SleepPalette.onAccent)
                        .frame(maxWidth: .infinity).padding(.vertical, 7)
                }.buttonStyle(GroveButtonStyle(.primary)).accessibilityIdentifier("scanBluetooth")
            }
            if !ring.isBusy && !encryptedBand.isBusy && !scanner.isHandingOff {
              if !scanner.rememberedDevices.isEmpty {
                SectionHeading(title: "已连接过的设备", subtitle: "选择要连接的手环")
                ForEach(scanner.rememberedDevices) { device in
                    let isCurrent = scanner.connectedDeviceID == device.id
                    let isPending = scanner.connectingID == device.id || scanner.pendingReconnect?.id == device.id
                    HStack {
                        Button { scanner.reconnect(device) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "link").foregroundStyle(SleepPalette.teal)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("\(device.name) · \(device.id.uuidString.prefix(4))").font(.system(size: 14, weight: .medium))
                                    Text("上次连接 \(device.lastConnected.formatted(.dateTime.month().day().hour().minute()))").font(.system(size: 11)).foregroundStyle(SleepPalette.muted)
                                }
                                Spacer()
                                if isCurrent {
                                    Label("已连接", systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(SleepPalette.teal)
                                } else if isPending {
                                    ProgressView().accessibilityLabel("正在重连")
                                } else {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                }
                            }.contentShape(Rectangle())
                        }.buttonStyle(GrovePressStyle()).disabled(isCurrent || isPending)
                        Menu {
                            Button("忘记此设备", role: .destructive) { scanner.forget(device) }
                        } label: { Image(systemName: "ellipsis").frame(width: 40, height: 40) }
                            .accessibilityLabel("设备选项")
                    }
                    Divider()
                }
              }
              if scanner.connectedName == nil {
              ForEach(scanner.devices) { device in
                Button { scanner.connect(device) } label: {
                    HStack {
                        Image(systemName: "sensor.fill").foregroundStyle(SleepPalette.deep)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(device.name).font(.system(size: 14))
                            Text("\(DevicePresentation.family(device.name).title) · \(device.rssi) dBm").font(.system(size: 10)).foregroundStyle(SleepPalette.muted)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 12))
                    }.padding(.vertical, 8).contentShape(Rectangle())
                }.buttonStyle(GrovePressStyle()).disabled(scanner.connectingID != nil || scanner.pendingReconnect != nil)
                Divider()
              }
              }
            }
            SectionHeading(title: "设备提供什么，就展示什么", subtitle: "兼容性取决于开放协议与数据权限")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 18) {
                capability("睡眠阶段", icon: "chart.bar.xaxis", detail: "深睡 · 浅睡 · REM · 清醒")
                capability("可用体征", icon: "heart.fill", detail: "心率 · 血氧 · HRV 等")
            }
            Text("连接后同步设备已有的睡眠与体征，没有睡眠也可保存体征。仅展示设备实际提供且可验证的值；未开放的指标不会补算。")
                .font(.system(size: 12)).foregroundStyle(SleepPalette.muted).lineSpacing(4)
            Text("设备兼容性以实际返回的数据为准。")
                .font(.system(size: 12)).foregroundStyle(SleepPalette.muted).lineSpacing(4)
            deviceDiagnostics
        }
    }

    private var deviceDiagnostics: some View {
        DisclosureGroup(isExpanded: $showsDiagnostics) {
            VStack(alignment: .leading, spacing: 16) {
                Text("日常同步无需开启验证。遇到读取问题时，可在这里检查数据与分享报告。")
                    .font(.system(size: 12)).foregroundStyle(SleepPalette.muted).lineSpacing(4)
                Toggle(isOn: $ring.validationEnabled) {
                    Label("下次连接时验证原始信号", systemImage: "waveform.path.ecg")
                        .font(.system(size: 13, weight: .medium))
                }.disabled(ring.isBusy || scanner.connectingID != nil || scanner.connectedName != nil)
                    .accessibilityIdentifier("enableDeviceValidation")
                Text("仅对下一次连接生效，最多额外等待约 45 秒。请保持佩戴并让 App 留在前台；未收到信号不代表设备不支持。")
                    .font(.system(size: 12)).foregroundStyle(SleepPalette.muted).lineSpacing(4)
                Button { showsValidation = true } label: {
                    Label("查看验证报告", systemImage: "doc.text.magnifyingglass")
                }.accessibilityIdentifier("deviceValidationReport")
                Button { showsWearableReport = true } label: {
                    Label("最近的手表与手环接入报告", systemImage: "applewatch")
                }.accessibilityIdentifier("latestWearableProbe")
                if !ring.events.isEmpty {
                    DisclosureGroup("同步详情") {
                        Text(ring.diagnosticReport).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                        ShareLink(item: ring.diagnosticReport) { Label("分享同步诊断", systemImage: "square.and.arrow.up") }
                    }
                }
                if scanner.connectedName != nil {
                    if scanner.kb09Key != nil {
                        Text(scanner.diagnosticReport).font(.caption).textSelection(.enabled)
                        ShareLink(item: scanner.diagnosticReport) { Label("分享设备诊断", systemImage: "square.and.arrow.up") }
                    } else {
                        deviceReadout
                        Button { scanner.inspectDevice() } label: { Label("重新检查设备", systemImage: "arrow.clockwise") }
                            .disabled(scanner.isReadingQCBand || scanner.isLocatingHKBand)
                            .disabled(scanner.isInspecting || ring.isBusy || scanner.wearable.isBusy).accessibilityIdentifier("refreshDeviceData")
                    }
                }
            }.padding(.top, 12)
        } label: {
            Label("设备诊断", systemImage: "stethoscope").font(.system(size: 13, weight: .medium))
        }.font(.system(size: 13))
    }

    private var currentHistoryKey: String? { scanner.kb09Key ?? scanner.qcBandDeviceKey }

    private var hkBandPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            if scanner.hkBandCharging {
                Label("充电中", systemImage: "bolt.fill").font(.caption).foregroundStyle(SleepPalette.teal)
            }
            if !scanner.isReadingQCBand && !scanner.isLocatingHKBand {
                Button { scanner.measureHKBand() } label: {
                    Label("佩戴测量", systemImage: "waveform.path.ecg")
                        .frame(maxWidth: .infinity)
                }.buttonStyle(GroveButtonStyle(.secondary))
                    .accessibilityHint("依次测量心率、血氧和压力")
                    .accessibilityIdentifier("measure" + scanner.hkModel)
            }
            Button { scanner.locateHKBand() } label: {
                Label(scanner.isLocatingHKBand ? "正在查找…" : "查找设备", systemImage: "wave.3.right.circle")
                    .frame(maxWidth: .infinity)
            }.buttonStyle(GroveButtonStyle(.secondary)).disabled(scanner.isReadingQCBand || scanner.isLocatingHKBand)
                .accessibilityIdentifier("locate" + scanner.hkModel)
            if let message = scanner.hkBandLocationMessage {
                Text(message).font(.caption).foregroundStyle(SleepPalette.muted)
            }
            if let message = scanner.hkBandMeasurementMessage {
                Text(message).font(.caption).foregroundStyle(SleepPalette.muted)
            }
        }
    }

    private func kb06Monitoring(device: String) -> some View {
        let now = Date.now
        let latest = KBMonitor.latestSamples(vitals.samples, device: device, now: now)
        let waiting = KBMonitor.allCases.filter {
            scanner.kbMonitors[$0]?.waiting(last: latest[$0.kind], since: scanner.kbEnabledSince[$0], now: now) == true
        }
        return VStack(alignment: .leading, spacing: 10) {
            DisclosureGroup("自动监测") {
                ForEach(KBMonitor.allCases, id: \.self) { kind in
                    if let state = scanner.kbMonitors[kind] {
                        Toggle(isOn: Binding(get: { state.enabled }, set: { scanner.updateMonitor(kind, enabled: $0) })) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(kind.rawValue).font(.subheadline.weight(.semibold))
                                    Text(state.intervalText).font(.caption).foregroundStyle(SleepPalette.muted)
                                    if scanner.updatingMonitor == kind { ProgressView() }
                                }
                                let date = latest[kind.kind]?.formatted(.dateTime.month().day().hour().minute()) ?? "—"
                                Text("最近采样：\(date)").font(.caption).foregroundStyle(SleepPalette.muted)
                            }
                        }.padding(.vertical, 6).disabled(scanner.kbBusy)
                    } else {
                        LabeledContent(kind.rawValue, value: "未读取").foregroundStyle(SleepPalette.muted)
                    }
                }
                if let message = scanner.monitorMessage { Text(message).font(.caption) }
            }.tint(SleepPalette.teal)
            if scanner.pollingKB06 {
                ProgressView("正在自动同步体征…").font(.caption)
            } else if let message = scanner.kb06PollMessage {
                Text(message).font(.caption)
            } else if scanner.canMeasureKB06 {
                Label("App 在前台时每 5 分钟同步体征", systemImage: "arrow.triangle.2.circlepath")
                    .font(.caption).foregroundStyle(SleepPalette.muted)
            }
            if !waiting.isEmpty {
                let names = waiting.map(\.rawValue).joined(separator: "、")
                Text("\(names)自动监测已开启，暂未收到\(waiting.contains { latest[$0.kind] != nil } ? "新" : "")采样数据")
                    .font(.caption).foregroundStyle(SleepPalette.ink).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("kb06WaitingForSamples")
            }
        }.padding(.vertical, 6)
    }

    @ViewBuilder private var kb06Measurement: some View {
        if let kind = scanner.kb06Measuring {
            ProgressView(scanner.kb06Stopping ? "正在停止…" : "正在测量" + kind.title + "，请保持静止")
            Button("停止测量") { scanner.stopKB06Measurement() }.disabled(scanner.kb06Stopping)
        } else {
            Button { scanner.measureKB06() } label: {
                Label("佩戴测量", systemImage: "waveform.path.ecg").frame(maxWidth: .infinity)
            }.buttonStyle(GroveButtonStyle(.secondary)).disabled(scanner.kbBusy)
                .accessibilityHint("依次测量心率和血氧").accessibilityIdentifier("measureKB06")
        }
        if let message = scanner.kb06MeasurementMessage {
            Text(message).font(.caption).foregroundStyle(SleepPalette.muted)
        }
    }

    private var displayedBattery: DeviceBatteryReading? {
        if scanner.connectedName != nil {
            return scanner.battery.flatMap { DeviceBatteryReading(level: $0, isPercentage: true) } ?? (scanner.wearableChannelDetected ? scanner.wearable.battery : nil)
        }
        guard scanner.connectingID == nil, !scanner.isScanning else { return nil }
        return ring.battery
    }
    private var ringPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Label("睡眠与体征同步", systemImage: "arrow.triangle.2.circlepath").font(.system(size: 16, weight: .semibold))
            Text(ring.status).font(.system(size: 12)).foregroundStyle(SleepPalette.muted)
            if let progress = ring.progress { ProgressView(value: progress).tint(SleepPalette.teal) }
            else if ring.isBusy { ProgressView().controlSize(.small) }
            if VeepooRingClient.enabled {
                Text("连接受支持的戒指后自动同步。请先结束其他 App 的同步，并保持本 App 打开。同步会校准设备时间，结束后释放蓝牙连接。")
                    .font(.system(size: 11)).foregroundStyle(SleepPalette.muted).lineSpacing(4)
            } else {
                Text("已识别设备通道，当前安装包尚未启用此通道的数据读取。")
                    .font(.system(size: 12)).foregroundStyle(SleepPalette.muted)
            }
            if let syncSummary = ring.syncSummary {
                Text(syncSummary).font(.system(size: 12)).foregroundStyle(SleepPalette.teal).lineSpacing(4)
            }
        }
    }

    private var deviceReadout: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "连接后的数据状态", subtitle: scanner.isInspecting ? "正在检查设备开放的数据…" : "连接成功后，仍需设备开放对应的数据")
            readout("电量", value: scanner.battery.map { "\($0)%" }, state: scanner.batteryState)
            readout("设备型号", value: scanner.modelNumber, state: scanner.modelState)
            if scanner.canControlHKBand {
                readout("\(scanner.hkModel) 数据通道", value: "已连接", state: .received)
            } else {
                readout("实时心率", value: scanner.liveHeartRate.map { "\($0) 次/分" }, state: scanner.heartRateState)
                readout("历史睡眠", value: nil, state: .failed(scanner.wearableChannelDetected ? "已开启接入验证，结果见接入报告" : VeepooRingClient.enabled && scanner.veepooChannelDetected ? "通道检查完成后自动同步" : "尚不支持此设备的数据通道"))
                Text("如果心率一直等待，请确认佩戴贴合，并在设备或配套 App 中开启心率广播（若支持）。不要先解绑或恢复出厂设置，以免丢失设备中的记录。")
                    .font(.system(size: 12)).foregroundStyle(SleepPalette.muted).lineSpacing(4)
            }
            DisclosureGroup("读取不到数据怎么办？") {
                Text("请确认设备已贴合佩戴并生成记录。蓝牙连接成功仅表示通道建立，历史数据可能还需要设备认证或协议适配。若设备支持写入系统健康，也可从下方导入；具体读取状态见设备诊断。")
                    .font(.system(size: 12)).foregroundStyle(SleepPalette.muted).lineSpacing(4).padding(.top, 8)
            }.font(.system(size: 13))
            DisclosureGroup("设备诊断") {
                VStack(alignment: .leading, spacing: 12) {
                    Text(scanner.diagnosticReport).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                    ShareLink(item: scanner.diagnosticReport) { Label("分享设备诊断", systemImage: "square.and.arrow.up") }
                }.padding(.top, 8)
            }.font(.system(size: 13))
        }
    }
    private func readout(_ title: String, value: String?, state: BLEReadState) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(title).font(.system(size: 13, weight: .medium))
            Spacer(minLength: 8)
            Text(value ?? state.label).font(.system(size: 12))
                .foregroundStyle(value == nil ? SleepPalette.muted : SleepPalette.teal)
                .multilineTextAlignment(.trailing)
        }
    }
    private var differences: some View {
        DisclosureGroup {
            Text("手机通过床面震动和环境声音间接观察；穿戴设备更贴近身体，通常还能使用心率、血氧等信号，因此数据可能更详细。摆放位置、同床者、宠物、背景声、佩戴松紧、算法、采样频率及统计时段都会影响结果。不同来源请分别看趋势，不宜直接把数值当作同一种测量。")
                .font(.system(size: 13)).foregroundStyle(SleepPalette.muted).lineSpacing(5).padding(.top, 12)
        } label: { Label("手机与设备数据为什么不一样？", systemImage: "info.circle").font(.system(size: 13, weight: .medium)) }
    }
    private func guideRow(_ number: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number).font(.system(size: 12, weight: .bold)).foregroundStyle(SleepPalette.teal)
                .frame(width: 25, height: 25).background(SleepPalette.teal.opacity(0.08), in: Circle())
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail).font(.system(size: 12)).foregroundStyle(SleepPalette.muted).lineSpacing(4)
            }
        }
    }
    private func capability(_ title: String, icon: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(SleepPalette.deep)
            Text(detail).font(.system(size: 11)).foregroundStyle(SleepPalette.muted)
        }
    }
    private func duration(seconds: Int) -> String {
        return String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
    private func savePhone() {
        guard let saved = phone.checkpoint, saved.end > saved.start, !saved.epochs.isEmpty else { message = "还没有采集到可保存的信号，请重新监测。"; return }
        do {
            let payload = saved.payload
            try payload.validate()
            if !records.contains(where: { $0.id == payload.id }) { context.insert(SleepRecord(payload)) }
            try context.save()
            phone.saved()
            message = "报告已保存在本机，可到“睡眠”查看本次记录。"
        } catch { context.rollback(); message = error.localizedDescription }
    }
    private func clearMessage() { message = nil; phone.error = nil }
}

struct PhoneReportView: View {
    let night: PhoneNight
    var isPreview = false
    @State private var metric = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SectionHeading(title: "声音与体动", subtitle: isPreview ? "模拟数据 · 仅预览，不会保存到睡眠记录" : "手机采集 · 睡眠分期仅供参考")
            HStack(alignment: .top) {
                reportNumber("有效声音采集", value: "\(night.coverageMinutes)", unit: "分", color: SleepPalette.teal)
                reportNumber("疑似鼾声", value: night.classifierAvailable ? "\(Int(night.snoreSeconds / 60))" : "--", unit: "分", color: SleepPalette.awake)
                reportNumber("疑似说话", value: night.classifierAvailable ? "\(Int(night.speechSeconds))" : "--", unit: "秒", color: SleepPalette.deep)
            }
            Picker("信号图表", selection: $metric) { Text("声音").tag(0); Text("体动").tag(1); Text("声音事件").tag(2) }.pickerStyle(.segmented)
            if night.epochs.isEmpty { Text("本次没有可用信号").foregroundStyle(SleepPalette.muted) }
            else {
                Chart(night.epochs) { epoch in
                    if metric == 0, epoch.audioSeconds > 0 {
                        BarMark(x: .value("时间", epoch.date), yStart: .value("底部", -80), yEnd: .value("声音", max(-80, epoch.soundDB)))
                            .foregroundStyle(SleepPalette.teal.opacity(0.65))
                    } else if metric == 1, let movement = epoch.movement {
                        BarMark(x: .value("时间", epoch.date), y: .value("体动 g", movement)).foregroundStyle(SleepPalette.deep.opacity(0.7))
                    } else if metric == 2, night.classifierAvailable {
                        BarMark(x: .value("时间", epoch.date), y: .value("疑似鼾声秒数", epoch.snoreSeconds))
                            .foregroundStyle(by: .value("事件", "疑似鼾声"))
                        BarMark(x: .value("时间", epoch.date), y: .value("疑似说话秒数", epoch.speechSeconds))
                            .foregroundStyle(by: .value("事件", "疑似说话"))
                    }
                }
                .chartForegroundStyleScale(["疑似鼾声": SleepPalette.awake, "疑似说话": SleepPalette.deep])
                .chartLegend(metric == 2 ? .visible : .hidden)
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) { _ in AxisValueLabel(format: .dateTime.hour().minute()) } }
                .chartYAxis { AxisMarks(position: .leading) }
                .frame(height: 175).accessibilityLabel("手机声音与体动时间图")
                Text(metric == 0 ? "单位 dBFS：麦克风的相对信号强度，不是经过校准的环境分贝。" : metric == 1 ? "单位 g：加速度偏离重力的幅度。床面震动不一定来自本人，空白表示没有体动数据。" : "声音分类置信度 ≥ 75% 的窗口累计时长，可能存在误识别；不能确认本人鼾声或梦话。")
                    .font(.system(size: 11)).foregroundStyle(SleepPalette.muted).lineSpacing(4)
            }
            VStack(alignment: .leading, spacing: 9) {
                Label(night.estimatedOnset.map { "估算入睡 \(SleepRecord.clock($0))" } ?? "暂不能估算入睡时间", systemImage: "moon.fill")
                    .font(.system(size: 14, weight: .semibold))
                Text(night.estimatedMinutes.map { "安静低体动窗口约 \(SleepRecord.durationText($0))。这是信号估算，清醒静卧也可能被计入。" } ?? "需要连续 15 个有足够声音和体动信号的安静分钟窗口。采集较短、没有体动或信号中断时不会给出睡眠时长。")
                    .font(.system(size: 12)).foregroundStyle(SleepPalette.muted).lineSpacing(4)
                Text("\(night.motionMinutes) 个分钟窗口有较明显体动，不等于清醒次数。")
                    .font(.system(size: 12)).foregroundStyle(SleepPalette.muted)
                if night.interrupted { Label("采集曾中断，图表只覆盖已有信号。", systemImage: "exclamationmark.circle").font(.system(size: 12)).foregroundStyle(SleepPalette.awake) }
                if !night.classifierAvailable { Text("声音分类不可用，未生成鼾声或说话统计。").font(.system(size: 12)).foregroundStyle(SleepPalette.muted) }
            }
            if night.snoreSeconds > 60 {
                Text("出现了较多疑似鼾声。可先减少睡前饮酒并观察侧卧后的变化；若长期打鼾且伴随憋醒、白天明显困倦，建议咨询医生。")
                    .font(.system(size: 12)).foregroundStyle(SleepPalette.muted).lineSpacing(4)
            }
        }.foregroundStyle(SleepPalette.ink)
    }
    private func reportNumber(_ title: String, value: String, unit: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.system(size: 11)).foregroundStyle(SleepPalette.muted)
            (Text(value).font(.system(size: 25, weight: .semibold, design: .rounded)) + Text(" \(unit)").font(.system(size: 11))).foregroundStyle(color)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
