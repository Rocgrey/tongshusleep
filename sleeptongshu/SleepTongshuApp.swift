import SwiftUI
import SwiftData

@main
struct SleepTongshuApp: App {
    @UIApplicationDelegateAdaptor(SleepAppDelegate.self) private var appDelegate
    @AppStorage("appAppearance") private var appearance = AppAppearance.fresh.rawValue
    @AppStorage("canopyPalette") private var canopyPalette = "pine"
    @AppStorage("canopyTexture") private var canopyTexture = "glass"
    @AppStorage("canopyNight") private var canopyNight = true
    @StateObject private var content = ContentStore()
    @StateObject private var routes = AppRoutes.shared
    @StateObject private var account = AccountStore.appStore()
    @StateObject private var membership = MembershipStore()
    private let container: ModelContainer?
    private let startupError: String?

    init() {
        do {
            let testing = ProcessInfo.processInfo.arguments.contains("-ui-testing")
            #if DEBUG
            if testing, ProcessInfo.processInfo.arguments.contains("-ui-testing-reset-theme") {
                UserDefaults.standard.set(AppAppearance.fresh.rawValue, forKey: "appAppearance")
                UserDefaults.standard.set("pine", forKey: "canopyPalette")
                UserDefaults.standard.set("glass", forKey: "canopyTexture")
                UserDefaults.standard.set(true, forKey: "canopyNight")
            }
            #endif
            container = try ModelContainer(for: SleepRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: testing, cloudKitDatabase: .none))
            startupError = nil
        } catch {
            container = nil
            startupError = error.localizedDescription
        }
    }

    var body: some Scene {
        WindowGroup {
            if let container {
                AppEntryView().environmentObject(account).environmentObject(content).environmentObject(routes)
                    .environmentObject(membership)
                    .modifier(MembershipLifecycle(store: membership, account: account))
                    .modelContainer(container).tint(SleepPalette.teal)
                    .buttonStyle(GrovePressStyle())
                    .scrollContentBackground(.hidden)
                    .background(SleepPalette.background)
                    .environment(\.canopyRevision, canopyPalette + canopyTexture)
                    .onOpenURL { routes.open($0) }
                    .onAppear { ReminderService.shared.install() }
                    .preferredColorScheme(testAppearance)
                    .environment(\.canopyForceStill, testingReducedMotion)
                    .environment(\.locale, Locale(identifier: "zh_CN"))
            } else {
                ContentUnavailableView("无法打开本地记录", systemImage: "externaldrive.badge.exclamationmark",
                                       description: Text(startupError ?? "请重新启动 App。原有记录不会被自动删除。"))
            }
        }
    }
    private var testAppearance: ColorScheme? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-ui-testing-light") { return .light }
        if args.contains("-ui-testing-dark") { return .dark }
        #endif
        return canopyNight || canopyTexture == "darkFrost" ? .dark : .light
    }
    private var testingReducedMotion: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-ui-testing-reduce-motion")
        #else
        return false
        #endif
    }
}

enum SleepPalette {
    static var background: Color { CanopyTheme.color { $0.background } }
    static var surface: Color { CanopyTheme.color { $0.surface } }
    static var ink: Color { CanopyTheme.color { $0.ink } }
    static var onAccent: Color { CanopyTheme.color { $0.onAccent } }
    static var muted: Color { CanopyTheme.color { $0.muted } }
    static var teal: Color { CanopyTheme.color { $0.accent } }
    static var rose: Color { CanopyTheme.color { $0.chart(0) } }
    static var recovery: Color { CanopyTheme.color { $0.tint(1) } }
    // Chart colors retain their identities across the decorative themes.
    static var mint: Color { CanopyTheme.color { $0.chart(2) } }
    static var deep: Color { CanopyTheme.color { $0.chart(3) } }
    static var rem: Color { CanopyTheme.color { $0.chart(1) } }
    static var awake: Color { CanopyTheme.color { $0.chart(6) } }
    static var line: Color { CanopyTheme.color { $0.line } }
    static var controlLine: Color { CanopyTheme.color { $0.muted } }

    // Existing semantic API, backed by the shared Canopy token catalog.
    enum Layout {
        static let compact: CGFloat = 8
        static let item: CGFloat = 12
        static let inset: CGFloat = 16
        static let page: CGFloat = 20
        static let section: CGFloat = 24
        static let radius: CGFloat = 20
        static let touch: CGFloat = 44
        static let contentWidth: CGFloat = 680
    }
    enum TypeStyle {
        static let heading = Font.title2.weight(.semibold)
        static let value = Font.largeTitle.weight(.semibold)
        static let action = Font.subheadline.weight(.semibold)
        static let note = Font.caption
    }
    enum Interaction {
        static let duration = 0.18
        static let pressedOpacity = 0.84
        static let disabledOpacity = 0.48
        static let pressedScale: CGFloat = 0.98
        static let shadowOpacity = 0.06
        static let shadowRadius: CGFloat = 3
    }
}

extension SleepStage {
    var color: Color {
        switch self { case .awake: SleepPalette.awake; case .rem: SleepPalette.rem; case .light: SleepPalette.mint; case .deep: SleepPalette.deep; case .unspecified: SleepPalette.teal; case .unobserved: SleepPalette.line; case .inBed: SleepPalette.muted.opacity(0.5) }
    }
}

enum SleepTab: Hashable {
    case sleep, classroom, assessment, relax, center

    static func destination(for route: String) -> Self {
        switch route {
        case "assessment": .assessment
        case "sleep-summary", "monitoring": .sleep
        case "breathing", "noise", "goodnight", "relax": .relax
        default: .classroom
        }
    }
}

struct RootTabView: View {
    @Environment(\.canopyRevision) private var themeRevision
    @EnvironmentObject private var routes: AppRoutes
    @EnvironmentObject private var content: ContentStore
    @AppStorage("appAppearance") private var appearance = AppAppearance.fresh.rawValue
    @EnvironmentObject private var account: AccountStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @Query private var records: [SleepRecord]
    @AppStorage("hasSeededDemoV1") private var hasSeededDemo = false
    @State private var tab = SleepTab.sleep
    @State private var showsMonitoring = false
    @State private var showsHealth = false
    @State private var errorMessage: String?
    @StateObject private var phone = PhoneSleepMonitor()
    @StateObject private var scanner = RingScanner()
    @StateObject private var ring = VeepooRingClient()
    @StateObject private var vitals = WearableVitalsStore.appStore()
    @StateObject private var healthOverview = HealthOverviewStore()
    @StateObject private var deviceSteps = DeviceStepsStore.appStore()
    @StateObject private var bia = BIAStore.appStore()
    @StateObject private var automaticSync = AutomaticSyncStore()
    @StateObject private var bioAlgorithm = BIOAlgorithmStore()
    @StateObject private var rawSensors = RawSensorSyncStore()
    @StateObject private var assessment = PSQIHistory.appStore()
    @StateObject private var sleepPlan = SleepPlanStore.appStore()
    @AppStorage("automaticHealthSyncV1") private var autoSync = true
    @State private var syncRevision = 0
    @State private var reportMilestone = DeviceReportMilestone(nil)
    private var syncIdentity: String {
        "\(account.session?.accessToken ?? "")|\(autoSync)|\(scenePhase == .active)|\(syncRevision)"
    }
    private var planUserID: Int? {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing"), !ProcessInfo.processInfo.arguments.contains("-ui-testing-account") { return 999 }
        #endif
        return account.session?.user.id
    }

    var body: some View {
        let _ = themeRevision
        TabView(selection: $tab) {
            SleepDashboardView(isSelected: tab == .sleep).tabItem { Label { Text("睡眠") } icon: { Image(uiImage: CanopyNavigationIcon.image(kind: 0)) } }.tag(SleepTab.sleep)
            SleepClassroomView(isSelected: tab == .classroom).tabItem { Label { Text("睡眠学堂") } icon: { Image(uiImage: CanopyNavigationIcon.image(kind: 1)) } }.tag(SleepTab.classroom)
            NavigationStack { PSQIView() }.tabItem { Label { Text("测睡眠") } icon: { Image(uiImage: CanopyNavigationIcon.image(kind: 2)) } }.tag(SleepTab.assessment)
            GroveRelaxView(isSelected: tab == .relax).tabItem { Label { Text("助眠工具") } icon: { Image(uiImage: CanopyNavigationIcon.image(kind: 3)) } }.tag(SleepTab.relax)
            GroveCenterView(isSelected: tab == .center).tabItem { Label { Text("用户中心") } icon: { Image(uiImage: CanopyNavigationIcon.image(kind: 4)) } }.tag(SleepTab.center)
        }
        .toolbarBackground(.visible, for: .tabBar)
        .onChange(of: routes.target) { _, target in
            if let target {
                tab = SleepTab.destination(for: target)
                if target == "monitoring" { showsMonitoring = true; routes.target = nil }
                if ["assessment", "relax"].contains(target) { routes.target = nil }
            }
        }
        .onAppear {
            if let route = routes.target {
                tab = SleepTab.destination(for: route)
                if route == "monitoring" { showsMonitoring = true; routes.target = nil }
                if ["assessment", "relax"].contains(route) { routes.target = nil }
            }
        }
        .sheet(isPresented: $showsMonitoring) { GroveModuleSheet { NavigationStack { MonitoringView() } } }
        .sheet(isPresented: $showsHealth) { GroveModuleSheet { NavigationStack { HealthOverviewView() } } }
        .task(id: "reminders|\(account.session?.user.id ?? 0)|\(scenePhase == .active)") {
            guard scenePhase == .active else { return }
            if account.session != nil { await ReminderService.shared.sync(account: account); await ReminderService.shared.apply(items: content.items) }
        }
        .environmentObject(phone)
        .environmentObject(scanner)
        .environmentObject(ring)
        .environmentObject(vitals)
        .environmentObject(healthOverview)
        .environmentObject(deviceSteps)
        .environmentObject(bia)
        .environmentObject(automaticSync)
        .environmentObject(bioAlgorithm)
        .environmentObject(rawSensors)
        .environmentObject(assessment)
        .environmentObject(sleepPlan)
        .modifier(BIOAutoConnectionLifecycle(scanner: scanner, ring: ring, encryptedBand: scanner.encryptedBand))
        .onChange(of: scanner.veepooChannelDetected && !scanner.isInspecting, initial: true) { _, ready in
            if ready { ring.syncIfReady(scanner: scanner, context: context, vitals: vitals) }
        }
        .onChange(of: "\(account.client.serviceID)|\(planUserID.map(String.init) ?? "signed-out")", initial: true) { _, _ in
            sleepPlan.load(service: account.client.serviceID, userID: planUserID)
            scanner.wearable.resetBIAStatus()
            bia.load(scope: planUserID.map { "\(account.client.serviceID)|\($0)" })
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { sleepPlan.refresh() }
            if phase == .background { scanner.wearable.cancelBIA() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in sleepPlan.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in sleepPlan.refresh() }
        .task(id: "plan-midnight|\(scenePhase == .active)|\(sleepPlan.ledger?.timeZoneID ?? TimeZone.current.identifier)") {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                let delay = max(1, sleepPlan.nextDayBoundary(after: .now).timeIntervalSinceNow)
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                sleepPlan.refresh()
            }
        }
        .task(id: "assessment|\(account.client.serviceID)|\(account.session?.user.id.description ?? "local")") {
            assessment.load(service: account.client.serviceID, userID: account.session?.user.id)
        }
        .environmentObject(scanner.encryptedBand)
        .onAppear {
            WhiteNoisePlayer.shared.scanner = scanner
            scanner.saveQCBandSleep = { [context] in try QCBandSleep.save($0, in: context) }
            scanner.saveQCBandVitals = { [weak vitals] in
                guard let vitals else { throw CancellationError() }
                try vitals.merge($0)
            }
            scanner.saveDeviceSteps = { [weak deviceSteps] days in
                guard let deviceSteps else { throw CancellationError() }
                deviceSteps.merge(days)
                if deviceSteps.saveError != nil { throw SleepDataError.invalidRecord }
            }
            scanner.syncQCBandIfNeeded()
            scanner.wearable.biaScope = { [weak bia] in bia?.scope }
            scanner.wearable.onBIAReports = { [weak bia] rows, scope in
                Task { await bia?.merge(rows, scope: scope) }
            }
            scanner.wearable.rawUploadScope = { [weak account] in
                guard let account, let session = account.session else { return nil }
                return "\(account.client.serviceID)|\(session.user.id)"
            }
        }
        .task(id: syncIdentity) {
            if account.session == nil { rawSensors.reset(); automaticSync.reset(); await SyncPreparationWorker.shared.clear() }
            guard autoSync, scenePhase == .active, !ProcessInfo.processInfo.arguments.contains("-ui-testing") else { return }
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            while !Task.isCancelled {
                let session = account.session
                let input = SyncPreparationInput(sleep: records.map(SleepSyncSnapshot.init), steps: deviceSteps.rows,
                    healthSteps: LocalStepDay.read(healthOverview.snapshot), vitals: vitals.samples)
                let batch = await SyncPreparationWorker.shared.prepare(input)
                guard !Task.isCancelled, session?.accessToken == account.session?.accessToken else { return }
                await automaticSync.sync(batch.requests, session: session, service: account.client.serviceID,
                    api: AutomaticSyncAPI(client: account.client), fingerprints: batch.fingerprints)
                do { try await Task.sleep(for: .seconds(45)) } catch { return }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in syncRevision += 1 }
        .onReceive(vitals.$samples.dropFirst()) { _ in syncRevision += 1 }
        .onReceive(deviceSteps.$rows.dropFirst()) { _ in syncRevision += 1 }
        .onReceive(healthOverview.$snapshot.dropFirst()) { _ in syncRevision += 1 }
        .onReceive(scanner.wearable.$report.map(DeviceReportMilestone.init).removeDuplicates()) { value in
            reportMilestone = value
        }
        .task(id: "bio|\(account.session?.accessToken ?? "")|\(autoSync)|\(scenePhase == .active)|\(reportMilestone.finished?.timeIntervalSince1970 ?? 0)") {
            if account.session == nil || (!autoSync && !BIOLocalSleep.available) { bioAlgorithm.reset() }
            guard BIOLocalSleep.available || autoSync else { return }
            guard scenePhase == .active, !ProcessInfo.processInfo.arguments.contains("-ui-testing") else { return }
            // Sleep analysis must not wait for a backlog of ordinary health uploads.
            while !Task.isCancelled {
                await bioAlgorithm.analyze(scanner.wearable.report, account: account, context: context)
                do { try await Task.sleep(for: .seconds(45)) } catch { return }
            }
        }
        .task(id: "\(account.session?.accessToken ?? "")|\(autoSync)|\(scenePhase == .active)|\(reportMilestone.rawFinished?.timeIntervalSince1970 ?? 0)|\(reportMilestone.finished?.timeIntervalSince1970 ?? 0)") {
            if account.session == nil { rawSensors.reset() }
            guard autoSync, scenePhase == .active, !ProcessInfo.processInfo.arguments.contains("-ui-testing") else { return }
            // Independent of cloud algorithms and long historical reads.
            while !Task.isCancelled {
                await rawSensors.sync(scanner.wearable.report, account: account)
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
            }
        }
        .onReceive(scanner.wearable.$report.compactMap { $0.flatMap(DeviceStepDay.read) }.removeDuplicates()) { day in
            deviceSteps.merge([day])
        }
        .onReceive(scanner.encryptedBand.$activityDays) { days in
            deviceSteps.merge(days.map { day in
                DeviceStepDay(device: WearableVital.deviceKey(day.deviceID.uuidString),
                              deviceName: day.deviceID == scanner.encryptedBand.deviceID ? scanner.encryptedBand.deviceName ?? "蓝牙设备" : deviceSteps.rows.first(where: { $0.device == WearableVital.deviceKey(day.deviceID.uuidString) })?.deviceName ?? "蓝牙设备",
                              day: day.day, steps: day.steps, readAt: day.updatedAt, dayBasis: "设备记录日期")
            })
        }
        .onReceive(scanner.wearable.$history) { history in
            guard let history else { return }
            if let report = scanner.wearable.report {
                do { try BIONight.save(BIONight.payloads(report: report, history: history), in: context) }
                catch { errorMessage = "夜间观测未能保存：\(error.localizedDescription)" }
            }
            do { scanner.wearable.didSaveHistory(count: try vitals.merge(history.vitals), total: history.vitals.count) }
            catch { scanner.wearable.didSaveHistory(count: nil, total: history.vitals.count, error: error.localizedDescription) }
        }
        .onReceive(scanner.encryptedBand.$batchID.dropFirst()) { _ in
            scanner.encryptedBand.save(in: context, vitals: vitals)
        }
        .onChange(of: scanner.latestVitals) { _, samples in
            let spaced = samples.filter { sample in
                let previous = vitals.samples.last { $0.device == sample.device && $0.kind == sample.kind && $0.origin == sample.origin }
                return previous.map { sample.date.timeIntervalSince($0.date) >= 60 } ?? true
            }
            guard !spaced.isEmpty else { return }
            do { try vitals.merge(spaced) } catch { errorMessage = "体征未能保存：\(error.localizedDescription)" }
        }
        .task {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-preview-monitor") { showsMonitoring = true }
            if ProcessInfo.processInfo.arguments.contains("-preview-health") { showsHealth = true }
            #endif
            #if targetEnvironment(macCatalyst)
            try? await Task.sleep(for: .milliseconds(500))
            if ProcessInfo.processInfo.arguments.contains("-compact-preview"),
               let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
                scene.sizeRestrictions?.minimumSize = CGSize(width: 390, height: 600)
                scene.requestGeometryUpdate(.Mac(systemFrame: CGRect(x: 480, y: 40, width: 430, height: 810)))
            }
            #endif
            let testing = ProcessInfo.processInfo.arguments.contains("-ui-testing")
            #if DEBUG
            if testing, ProcessInfo.processInfo.arguments.contains("-ui-testing-device-sleep"),
               let sample = SampleSleepRecords.makeMonth().first {
                if ProcessInfo.processInfo.arguments.contains("-ui-testing-dense-bio") {
                    BIONightPerformanceFixture.make().forEach { context.insert(SleepRecord($0)) }
                } else if ProcessInfo.processInfo.arguments.contains("-ui-testing-hk90") {
                    var payload = sample.payload
                    let model = QCBandSleep.testConnection ?? "HK90"
                    let device = WearableVital.deviceKey("ui-testing-" + model.lowercased())
                    let label = model + " · 界面测试 · 非本人数据"
                    payload.source = .band
                    payload.metadata = SleepMetadata(externalSource: label, externalID: "qcband:\(device):\(Int(payload.start.timeIntervalSince1970))")
                    context.insert(SleepRecord(payload))
                    if let asleep = payload.segments.first(where: { $0.stage.isAsleep }) {
                        var readings: [(VitalKind, Double)] = [(.heart, 63)]
                        if ProcessInfo.processInfo.arguments.contains("-ui-testing-hk90-optional-vitals") {
                            readings += [(.oxygen, 98), (.stress, 62), (.hrv, 44), (.temperature, 36.2)]
                        }
                        try? vitals.merge(readings.map { kind, value in
                            WearableVital(device: device, deviceLabel: label, date: asleep.start, kind: kind,
                                          value: value, origin: QCBandSleep.vitalOrigin(for: label))
                        })
                    }
                } else {
                var payload = sample.payload
                payload.source = .band; payload.metadata = SleepMetadata(externalSource: "设备界面测试示例 · 非真实数据")
                context.insert(SleepRecord(payload))
                }
                try? context.save()
            }
            #endif
            // Production examples live only in SleepExampleCharts, never in the health store.
            guard testing, !ProcessInfo.processInfo.arguments.contains("-ui-testing-empty-sleep") else { return }
            do {
                if records.isEmpty {
                    SampleSleepRecords.makeMonth().forEach { context.insert($0) }
                    try context.save()
                }
                hasSeededDemo = true
            } catch {
                context.rollback()
                errorMessage = error.localizedDescription
            }
        }
        .alert("记录未能保存", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }
}

struct SectionHeading: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.headline).foregroundStyle(SleepPalette.ink)
            if let subtitle { Text(subtitle).font(SleepPalette.TypeStyle.note).foregroundStyle(SleepPalette.muted) }
        }
    }
}

struct SourceTag: View {
    let source: SleepDataSource
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(source == .sample ? SleepPalette.awake : SleepPalette.teal).frame(width: 5, height: 5)
            Text(source.label).font(.system(size: 11, weight: .medium)).foregroundStyle(SleepPalette.muted)
        }
    }
}

struct MetricHelp: Identifiable {
    let title: String
    let body: String
    var references: [SleepReference] = []
    var id: String { title }
}

struct MetricHelpSheet: View {
    @Environment(\.dismiss) private var dismiss
    let help: MetricHelp
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    SectionHeading(title: help.title)
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                        .accessibilityLabel("关闭说明")
                }.padding(.horizontal, 26).padding(.top, 18).padding(.bottom, 8)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(help.body).font(.system(size: 15)).foregroundStyle(SleepPalette.muted).lineSpacing(6)
                        if !help.references.isEmpty {
                            Divider()
                            Text("参考资料").font(.system(size: 14, weight: .semibold))
                            ForEach(help.references) { reference in
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(reference.title).font(.system(size: 13, weight: .medium))
                                    Text("原文：\(reference.originalTitle)").font(.system(size: 12)).foregroundStyle(SleepPalette.muted)
                                    Text(reference.author).font(.system(size: 12)).foregroundStyle(SleepPalette.muted)
                                }
                            }
                        }
                    }.padding(26).padding(.top, -8).frame(maxWidth: 680).frame(maxWidth: .infinity)
                }
            }.background { CanopyBackdrop() }
        }.presentationDetents([.large]).presentationDragIndicator(.visible)
    }
}
