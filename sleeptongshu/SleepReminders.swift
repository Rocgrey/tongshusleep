import SwiftUI
import UserNotifications
import Combine

enum SleepReminderContent {
    static let snoozeMinutes = [5, 15, 30, 45, 60, 90]
    static func snooze(minutes: Int, needsBand: Bool = false) -> UNNotificationRequest? {
        guard snoozeMinutes.contains(minutes) else { return nil }
        let content = bedtime()
        if needsBand { content.body = "准备睡觉了？睡前记得连接手环。若已经连接，可忽略这条提示。" }
        return UNNotificationRequest(identifier: "goodnight-snooze", content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(minutes * 60), repeats: false))
    }
    static func morning() -> UNMutableNotificationContent {
        let value = UNMutableNotificationContent()
        value.title = "早安，看看昨晚的休息"
        value.body = "打开 App 同步睡眠记录，看看自己的变化。"
        value.userInfo = ["route": "sleep-summary"]; value.sound = .default
        return value
    }
    static func bedtime() -> UNMutableNotificationContent {
        let value = UNMutableNotificationContent()
        value.title = "到时间，给自己一点放松"
        value.body = "今晚的晚安卡已准备好。"
        value.userInfo = ["route": "goodnight"]; value.sound = .default
        return value
    }
}

@MainActor final class AppRoutes: ObservableObject {
    static let shared = AppRoutes()
    @Published var target: String?
    @Published private(set) var deliveryID = UUID()
    func receive(_ value: String) {
        target = Self.valid(value) ? value : "goodnight"
        deliveryID = UUID()
    }
    static func valid(_ value: String) -> Bool {
        ["breathing", "noise", "goodnight", "relax", "monitoring", "classroom", "sleep-summary", "assessment"].contains(value) ||
        value.range(of: "^content/[a-zA-Z0-9_-]{1,80}$", options: .regularExpression) != nil
    }
    func open(_ url: URL) {
        guard url.scheme == "sleeptongshu", let host = url.host else { return }
        let route = host + url.path
        receive(route)
    }
}

final class SleepAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        CourseOrientation.supported
    }
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        ReminderService.shared.install()
        return true
    }
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in ReminderService.shared.deviceToken = deviceToken.map { String(format: "%02x", $0) }.joined() }
    }
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Task { @MainActor in ReminderService.shared.remoteStatus = "远程推送暂不可用，本地提醒仍可使用。" }
    }
}

@MainActor final class ReminderService: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = ReminderService()
    @Published var deviceToken: String? {
        didSet { if let account = activeAccount, deviceToken != oldValue { Task { await sync(account: account) } } }
    }
    private weak var activeAccount: AccountStore?
    @Published var remoteStatus = "远程推送待配置"
    @Published var message: String?
    @Published private(set) var snoozeAt: Date?
    private var snoozeRevision = UUID()
    private var schedulingSnooze = false
    static var pushEnabled: Bool { Bundle.main.object(forInfoDictionaryKey: "SleepPushEnabled") as? String == "YES" }
    func install() { UNUserNotificationCenter.current().delegate = self }
    func apply(items: [ClassroomItem]) async {
        let center = UNUserNotificationCenter.current()
        let defaults = UserDefaults.standard
        let daily = defaults.bool(forKey: "dailyReminder"), bedtime = defaults.bool(forKey: "bedtimeReminder")
        let morning = defaults.bool(forKey: "morningReminder")
        center.removePendingNotificationRequests(withIdentifiers: ["bedtime", "morning"] + (0..<14).map { "daily-\($0)" })
        guard daily || bedtime || morning else { return }
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound, .badge]) else {
                message = "提醒未开启，请在系统设置中允许通知。"; return
            }
            if morning {
                let minute = defaults.object(forKey: "wakeMinute") as? Int ?? 420
                try await center.add(UNNotificationRequest(identifier: "morning", content: SleepReminderContent.morning(), trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: minute / 60, minute: minute % 60), repeats: true)))
            }
            if defaults.bool(forKey: "remoteReminders"), Self.pushEnabled {
                registerIfSupported()
                message = "起床提醒在本机安排；睡前和每日内容使用远程推送。"
                return
            }
            let calendar = Calendar.current
            if bedtime {
                let minute = defaults.object(forKey: "bedtimeMinute") as? Int ?? 1320
                let notification = SleepReminderContent.bedtime()
                try await center.add(UNNotificationRequest(identifier: "bedtime", content: notification, trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: minute / 60, minute: minute % 60), repeats: true)))
            }
            if daily {
                let minute = defaults.object(forKey: "dailyMinute") as? Int ?? 1200
                let articles = items.filter { $0.kind == "article" }.shuffled()
                for index in 0..<14 {
                    let day = calendar.date(byAdding: .day, value: index, to: .now)!
                    var parts = calendar.dateComponents([.year, .month, .day], from: day)
                    parts.hour = minute / 60; parts.minute = minute % 60
                    guard let date = calendar.date(from: parts), date > .now else { continue }
                    let notification = UNMutableNotificationContent()
                    notification.title = "今天，了解一点睡眠"; notification.body = "一小段阅读，陪你慢慢建立自己的休息节奏。"
                    notification.userInfo = ["route": articles.isEmpty ? "classroom" : "content/" + articles[index % articles.count].id]
                    notification.sound = .default
                    try await center.add(UNNotificationRequest(identifier: "daily-\(index)", content: notification, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
                }
            }
            message = "本地提醒已更新；每日内容已安排未来两周，打开 App 时续排。"
        } catch { message = "提醒未能保存，请稍后再试。" }
    }
    /// Explicit snooze only: never infer wakefulness from missing wearable data.
    func remind(afterMinutes minutes: Int, needsBand: Bool = false) async -> String {
        guard !schedulingSnooze else { return "提醒正在保存，请稍候。" }
        guard let request = SleepReminderContent.snooze(minutes: minutes, needsBand: needsBand) else { return "请选择可用的提醒时长。" }
        schedulingSnooze = true
        defer { schedulingSnooze = false }
        let revision = UUID()
        snoozeRevision = revision
        let center = UNUserNotificationCenter.current()
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound, .badge]) else { return "请在系统设置中允许通知，再设置提醒。" }
            guard revision == snoozeRevision else { return "已取消本次提醒" }
            try await center.add(request)
            guard revision == snoozeRevision else {
                center.removePendingNotificationRequests(withIdentifiers: ["goodnight-snooze"])
                return "已取消本次提醒"
            }
            snoozeAt = Date.now.addingTimeInterval(TimeInterval(minutes * 60))
            return "已设置\(minutes)分钟后的本机提醒"
        } catch { return "提醒暂未设置，请稍后重试。" }
    }
    func cancelSnooze() {
        snoozeRevision = UUID()
        snoozeAt = nil
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["goodnight-snooze"])
        center.removeDeliveredNotifications(withIdentifiers: ["goodnight-snooze"])
    }
    func refreshSnooze() async {
        let revision = snoozeRevision
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        guard revision == snoozeRevision, !schedulingSnooze else { return }
        let trigger = requests.first { $0.identifier == "goodnight-snooze" }?.trigger as? UNTimeIntervalNotificationTrigger
        snoozeAt = trigger?.nextTriggerDate()
    }
    private func registerIfSupported() {
        guard Self.pushEnabled else {
            remoteStatus = "此安装包尚未启用系统推送签名，请使用启用推送的版本。"
            return
        }
        UIApplication.shared.registerForRemoteNotifications()
        if deviceToken == nil { remoteStatus = "正在登记此手机的通知接收信息…" }
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let route = response.notification.request.content.userInfo["route"] as? String ?? "goodnight"
        Task { @MainActor in AppRoutes.shared.receive(route) }
        completionHandler()
    }
    func sync(account: AccountStore) async {
        activeAccount = account
        guard let session = account.session else { return }
        struct Preferences: Encodable { var daily: Bool; var bedtime: Bool; var daily_minute: Int; var bedtime_minute: Int; var timezone: String }
        let d = UserDefaults.standard
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard account.session?.user.id == session.user.id else { return }
        let allowed = [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
        let remote = d.bool(forKey: "remoteReminders") && allowed && Self.pushEnabled
        let body = Preferences(daily: remote && d.bool(forKey: "dailyReminder"), bedtime: remote && d.bool(forKey: "bedtimeReminder"), daily_minute: d.object(forKey: "dailyMinute") as? Int ?? 1200, bedtime_minute: d.object(forKey: "bedtimeMinute") as? Int ?? 1320, timezone: TimeZone.current.identifier)
        do {
            _ = try await account.client.request("notifications/preferences", method: "PUT", body: JSONEncoder().encode(body), authenticated: true, token: session.accessToken)
            guard account.session?.accessToken == session.accessToken else { return }
            if remote, let deviceToken {
                struct Device: Encodable { var token: String; var environment: String }
                let environment = Bundle.main.object(forInfoDictionaryKey: "SleepAPNSEnvironment") as? String ?? "sandbox"
                _ = try await account.client.request("notifications/devices", method: "POST", body: JSONEncoder().encode(Device(token: deviceToken, environment: environment)), authenticated: true, token: session.accessToken)
                remoteStatus = "此手机已登记，可接收已订阅的后台通知。"
            } else if remote {
                registerIfSupported()
            } else {
                await unregister(account: account)
                remoteStatus = !Self.pushEnabled && d.bool(forKey: "remoteReminders") ? "此安装包尚未启用系统推送签名。" : "远程提醒未开启，或系统尚未允许通知。"
            }
        } catch { remoteStatus = "远程提醒尚未同步，本地提醒设置保留。" }
    }
    func unregister(account: AccountStore) async {
        guard let deviceToken, let session = account.session else { return }
        struct Body: Encodable { let token: String }
        _ = try? await account.client.request("notifications/devices/unregister", method: "POST", body: JSONEncoder().encode(Body(token: deviceToken)), authenticated: true, token: session.accessToken)
    }
}

struct ReminderSettingsView: View {
    @EnvironmentObject private var content: ContentStore
    @EnvironmentObject private var account: AccountStore
    @StateObject private var service = ReminderService.shared
    @AppStorage("dailyReminder") private var daily = false
    @AppStorage("bedtimeReminder") private var bedtime = false
    @AppStorage("dailyMinute") private var dailyMinute = 1200
    @AppStorage("bedtimeMinute") private var bedtimeMinute = 1320
    @AppStorage("wakeMinute") private var wakeMinute = 420
    @AppStorage("morningReminder") private var morning = false
    @AppStorage("remoteReminders") private var remote = false
    @State private var help: MetricHelp?
    private func time(_ binding: Binding<Int>) -> Binding<Date> {
        Binding(get: { Calendar.current.date(bySettingHour: binding.wrappedValue / 60, minute: binding.wrappedValue % 60, second: 0, of: .now) ?? .now }, set: { date in let c = Calendar.current.dateComponents([.hour, .minute], from: date); binding.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0) })
    }
    var body: some View {
        Form {
            Section {
                SleepScheduleArt(bedtime: bedtimeMinute, wake: wakeMinute).frame(width: 126, height: 126).frame(maxWidth: .infinity)
                DatePicker("准备睡觉", selection: time($bedtimeMinute), displayedComponents: .hourAndMinute)
                DatePicker("计划起床", selection: time($wakeMinute), displayedComponents: .hourAndMinute)
            } header: { Text("我的作息") }
            Section("提醒") {
                Toggle("睡前晚安卡", isOn: $bedtime)
                Toggle("起床看睡眠", isOn: $morning)
                Button("取消本次定时提醒") { service.cancelSnooze(); service.message = "已取消本次定时提醒" }
            }
            Section("提醒方式") {
                Toggle("使用远程内容推送", isOn: $remote)
            }
            Section("每日内容") { Toggle("每日内容提醒", isOn: $daily); DatePicker("提醒时间", selection: time($dailyMinute), displayedComponents: .hourAndMinute).disabled(!daily) }
            Section {
                Button("保存提醒设置") { Task { await service.apply(items: content.items); await service.sync(account: account) } }
                if let message = service.message { Text(message).font(.footnote) }
                Text(service.remoteStatus).font(.footnote).foregroundStyle(.secondary)
                Button { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } } label: {
                    Label("打开系统通知设置", systemImage: "bell.badge")
                }
                Button {
                    help = .init(title: "作息与提醒", body: "睡前晚安卡在准备睡觉的时间提醒；起床提醒仅提示你打开 App 查看和同步，不保证届时已有记录。\n\n起床提醒与晚安卡中由你主动选择时长的定时提醒由本机安排，不依赖远程推送；远程每日内容和睡前提醒需要后台与推送签名就绪，未启用推送签名的版本使用本机提醒。睡眠摘要只在打开 App 后展示。后台时间投递可能受系统设置影响。\n\n不会根据没有睡眠记录推断你还没睡着，不自动每半小时提醒。锁屏不展示睡眠分期、心率等私人信息。关闭开关并保存即可退订。")
                } label: { Label("提醒说明", systemImage: "info.circle") }
            }
        }.navigationTitle("作息与提醒").toolbar(.visible, for: .navigationBar)
            .sheet(item: $help) { MetricHelpSheet(help: $0) }
    }
}
