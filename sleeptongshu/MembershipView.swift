import SwiftUI

struct MembershipView: View {
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var membership: MembershipStore
    @Environment(\.openURL) private var openURL
    @State private var code = ""
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if let message = membership.message {
                    Label(message, systemImage: "info.circle").font(.subheadline).foregroundStyle(SleepPalette.ink)
                        .accessibilityIdentifier("membershipMessage")
                }
                if account.session == nil {
                    Button("登录查看会员") { account.open(.profile) }.buttonStyle(GroveButtonStyle(.primary))
                } else if let status = membership.status {
                    if !status.phoneVerified { phoneVerification(status) }
                    ForEach(membership.plans) { plan in planCard(plan, status: status) }
                    HStack {
                        Button { Task { await membership.refresh(account) } } label: { Label("同步权益", systemImage: "arrow.clockwise") }
                        Spacer()
                        Button { Task { await membership.restore(account) } } label: { Label("恢复购买", systemImage: "arrow.counterclockwise") }
                            .disabled(!status.storeAvailable || membership.isPurchasing)
                    }.font(.subheadline).tint(SleepPalette.teal)
                    Text("在官网完成付款后，使用相同手机号登录 App；返回此页会同步会员权益。")
                        .font(.footnote).foregroundStyle(SleepPalette.muted)
                    Text("月卡和年卡按官网连续订阅规则续费；永久会员长期有效。价格、续费和退款规则以官网说明为准。")
                        .font(.footnote).foregroundStyle(SleepPalette.muted)
                } else if membership.isLoading {
                    ProgressView("正在同步会员")
                } else {
                    Button("重试同步会员") { Task { await membership.refresh(account) } }.buttonStyle(GroveButtonStyle(.secondary))
                }
            }.padding(18).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }.background { CanopyBackdrop() }
            .navigationTitle("睡眠会员").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .task { await membership.refresh(account) }
            .refreshable { await membership.refresh(account) }
            .onDisappear { code = "" }
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 16) {
                CanopyTreeArt().frame(width: 112, height: 112).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text(membership.status?.title ?? "睡眠会员").font(.system(.title, design: .rounded, weight: .bold))
                        .accessibilityIdentifier("membershipTitle")
                    if let status = membership.status, status.isActive {
                        Label("会员权益已生效", systemImage: "checkmark.seal.fill").font(.subheadline).foregroundStyle(SleepPalette.teal)
                        if let expiry = status.expiresAt {
                            Text("有效期至 " + Date(timeIntervalSince1970: expiry).formatted(date: .abbreviated, time: .omitted)).font(.caption)
                        } else { Text("长期有效").font(.subheadline) }
                    } else {
                        Text("完整视频课程 · 新增内容").font(.subheadline).foregroundStyle(SleepPalette.muted)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Label("网站与 App，同一手机号共享会员", systemImage: "person.crop.circle.badge.checkmark")
                .font(.footnote).foregroundStyle(SleepPalette.muted)
        }.padding(18).background { CanopyCardSurface() }
    }
    private func planCard(_ plan: MembershipPlan, status: MembershipStatus) -> some View {
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Label(plan.title, systemImage: plan.id == "lifetime" ? "sparkles" : "moon.stars.fill")
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                Spacer()
                Text("¥\(plan.price)").font(.system(.title, design: .rounded, weight: .bold))
            }
            Label(plan.days.map { "\($0) 天完整课程" } ?? "完整课程，长期有效", systemImage: "play.rectangle.fill")
                .font(.subheadline).foregroundStyle(SleepPalette.muted)
            if status.isActive && status.plan == "lifetime" {
                Label("已享永久会员权益", systemImage: "checkmark.circle.fill").font(.subheadline).foregroundStyle(SleepPalette.teal)
            }
            Button { openURL(checkoutURL(for: plan)) } label: {
                Label("前往官网开通" + plan.title, systemImage: "safari")
                    .frame(maxWidth: .infinity).frame(minHeight: 44)
            }.buttonStyle(GroveButtonStyle(.primary, color: planTint(plan.id)))
                .accessibilityIdentifier("membershipBuy-" + plan.id)
        }.padding(18).background { CanopyCardSurface(tint: planTint(plan.id)) }
    }
    private func planTint(_ id: String) -> Color {
        switch id {
        case "month": SleepPalette.teal
        case "year": SleepPalette.awake
        default: SleepPalette.rose
        }
    }
    private func checkoutURL(for plan: MembershipPlan) -> URL {
        var components = URLComponents(string: "https://sleep.tongshugene.net/")!
        components.queryItems = [URLQueryItem(name: "app_checkout", value: "1"),
                                 URLQueryItem(name: "plan", value: plan.id)]
        components.fragment = "pricing"
        return components.url!
    }
    @ViewBuilder private func phoneVerification(_ status: MembershipStatus) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("验证手机号，同步已有会员", systemImage: "iphone.gen3.radiowaves.left.and.right").font(.headline)
            if status.hasPhone {
                if membership.verificationID != nil {
                    TextField("短信验证码", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode)
                        .textFieldStyle(.roundedBorder).accessibilityIdentifier("membershipVerificationCode")
                    Button("验证并同步") { Task { await membership.confirmVerification(code: code, account: account); code = "" } }
                        .buttonStyle(GroveButtonStyle(.primary)).disabled(code.count != 6 || membership.isLoading)
                }
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let remaining = max(0, Int(ceil((membership.retryAt ?? .distantPast).timeIntervalSince(context.date))))
                    Button(remaining > 0 ? "\(remaining) 秒后可重发" : "获取短信验证码") { Task { await membership.requestVerification(account) } }
                        .buttonStyle(GroveButtonStyle(.secondary)).disabled(remaining > 0 || membership.isLoading)
                }
            } else { Text("此账号尚未绑定手机号，请联系管理员核实绑定。").font(.subheadline) }
        }.padding(18).background { CanopyCardSurface() }
    }
}
