import SwiftUI
import StoreKit

struct MembershipView: View {
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var membership: MembershipStore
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
                    if !status.storeAvailable {
                        Text("Apple 内购暂未开放；已有网站会员可同步使用。")
                            .font(.footnote).foregroundStyle(SleepPalette.muted)
                    }
                    Text("月卡 30 天，年卡 365 天，永久会员长期有效。Apple 购买以系统确认页显示的价格和条款为准。")
                        .font(.footnote).foregroundStyle(SleepPalette.muted)
                } else if membership.isLoading {
                    ProgressView("正在同步会员")
                } else {
                    Button("重试同步会员") { Task { await membership.refresh(account) } }.buttonStyle(GroveButtonStyle(.secondary))
                }
            }.padding(18).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }.background { CanopyBackdrop() }
            .navigationTitle("睡眠会员").navigationBarTitleDisplayMode(.inline)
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
        let product = membership.products.first { $0.id == plan.productID }
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Label(plan.title, systemImage: plan.id == "lifetime" ? "sparkles" : "moon.stars.fill")
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                Spacer()
                Text(product?.displayPrice ?? "¥\(plan.price)").font(.system(.title, design: .rounded, weight: .bold))
            }
            Label(plan.days.map { "\($0) 天完整课程" } ?? "完整课程，长期有效", systemImage: "play.rectangle.fill")
                .font(.subheadline).foregroundStyle(SleepPalette.muted)
            if status.isActive && status.plan == "lifetime" {
                Label("已享永久会员权益", systemImage: "checkmark.circle.fill").font(.subheadline).foregroundStyle(SleepPalette.teal)
            } else {
                Button {
                    if let product { Task { await membership.purchase(product, account: account) } }
                } label: {
                    HStack {
                        if membership.isPurchasing { ProgressView() }
                        Label(product == nil ? "暂未开放购买" : "开通" + plan.title, systemImage: "lock.open.fill")
                    }.frame(maxWidth: .infinity).frame(minHeight: 44)
                }.buttonStyle(GroveButtonStyle(plan.id == "year" ? .primary : .secondary))
                    .disabled(product == nil || !status.storeAvailable || membership.isPurchasing || !status.phoneVerified)
                    .accessibilityIdentifier("membershipBuy-" + plan.id)
            }
        }.padding(18).background { CanopyCardSurface() }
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
