import Foundation
import Combine
import StoreKit
import SwiftUI

struct MembershipPlan: Decodable, Identifiable {
    let id: String
    let title: String
    let price: Int
    let days: Int?
    let productID: String
    enum CodingKeys: String, CodingKey { case id, title, price, days; case productID = "product_id" }
}

struct MembershipStatus: Decodable {
    let active: Bool
    let plan: String?
    let expiresAt: Double?
    let source: String?
    let userID: Int
    let phoneVerified: Bool
    let hasPhone: Bool
    let appAccountToken: UUID
    let storeAvailable: Bool
    let syncMessage: String?
    var isActive: Bool { active && (expiresAt.map { $0 > Date.now.timeIntervalSince1970 } ?? (plan == "lifetime")) }
    var title: String {
        guard isActive else { return "普通会员" }
        return plan == "lifetime" ? "永久会员" : plan == "year" ? "年卡会员" : "月卡会员"
    }
    enum CodingKeys: String, CodingKey {
        case active, plan, source
        case expiresAt = "expires_at", userID = "user_id", phoneVerified = "phone_verified", hasPhone = "has_phone"
        case appAccountToken = "app_account_token", storeAvailable = "store_available", syncMessage = "sync_message"
    }
}

@MainActor final class MembershipStore: ObservableObject {
    @Published private(set) var status: MembershipStatus?
    @Published private(set) var plans: [MembershipPlan] = []
    @Published private(set) var products: [Product] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isPurchasing = false
    @Published private(set) var message: String?
    @Published private(set) var verificationID: String?
    @Published private(set) var retryAt: Date?
    private var scope = ""

    func bind(_ account: AccountStore) {
        let next = Self.key(account)
        guard next != scope else { return }
        scope = next; status = nil; plans = []; products = []; message = nil
        verificationID = nil; retryAt = nil; isLoading = false; isPurchasing = false
    }
    private static func key(_ account: AccountStore) -> String {
        account.client.serviceID + "|" + (account.session?.user.id.description ?? "signed-out")
    }
    private func accept(_ bytes: Data, account: AccountStore, capturedScope: String) throws {
        let value = try JSONDecoder().decode(MembershipStatus.self, from: bytes)
        guard scope == capturedScope, Self.key(account) == capturedScope,
              value.userID == account.session?.user.id else { throw CancellationError() }
        status = value; message = value.syncMessage
    }
    func refresh(_ account: AccountStore) async {
        bind(account)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing"), ProcessInfo.processInfo.arguments.contains("-ui-testing-membership") {
            status = MembershipStatus(active: !ProcessInfo.processInfo.arguments.contains("-ui-testing-nonmember"),
                plan: "lifetime", expiresAt: nil, source: "website", userID: account.session?.user.id ?? -1,
                phoneVerified: true, hasPhone: true, appAccountToken: UUID(uuidString: "12345678-1234-1234-1234-123456789012")!,
                storeAvailable: false, syncMessage: nil)
            let catalog: [(String, String, Int, Int?)] = [("month", "月卡", 29, 30), ("year", "年卡", 249, 365), ("lifetime", "永久会员", 899, nil)]
            plans = catalog.map {
                MembershipPlan(id: $0.0, title: $0.1, price: $0.2, days: $0.3, productID: "synthetic." + $0.0)
            }
            message = "界面测试 · 示例会员，非实际权益"
            return
        }
        #endif
        guard let session = account.session, !isLoading else { return }
        let captured = scope
        isLoading = true
        defer { if captured == scope { isLoading = false } }
        do {
            let bytes = try await account.client.request("membership/me", authenticated: true, token: session.accessToken)
            try accept(bytes, account: account, capturedScope: captured)
            struct Catalog: Decodable { let items: [MembershipPlan] }
            let catalog = try JSONDecoder().decode(Catalog.self, from: await account.client.request("membership/plans"))
            guard captured == scope, Self.key(account) == captured else { return }
            plans = catalog.items
            if status?.storeAvailable == true {
                let loaded = try await Product.products(for: plans.map(\.productID))
                guard captured == scope, Self.key(account) == captured else { return }
                products = loaded
            } else { products = [] }
        } catch is CancellationError { }
        catch { if captured == scope { message = error.localizedDescription } }
    }
    func requestVerification(_ account: AccountStore) async {
        guard !isLoading, retryAt.map({ $0 <= .now }) ?? true else { return }
        let captured = scope
        isLoading = true
        defer { if captured == scope { isLoading = false } }
        do {
            struct Response: Decodable { let request_id: String; let retry_after: Double }
            let bytes = try await account.client.request("membership/phone/request", method: "POST", authenticated: true)
            let result = try JSONDecoder().decode(Response.self, from: bytes)
            guard captured == scope, Self.key(account) == captured else { return }
            verificationID = result.request_id; retryAt = .now.addingTimeInterval(result.retry_after)
            message = "验证码已提交发送，请查看当前账号手机号的短信。"
        } catch { if captured == scope { message = error.localizedDescription } }
    }
    func confirmVerification(code: String, account: AccountStore) async {
        guard !isLoading, let verificationID else { return }
        let captured = scope
        isLoading = true
        defer { if captured == scope { isLoading = false } }
        do {
            struct Body: Encodable { let request_id: String; let code: String }
            let bytes = try await account.client.request("membership/phone/confirm", method: "POST",
                body: JSONEncoder().encode(Body(request_id: verificationID, code: code)), authenticated: true)
            try accept(bytes, account: account, capturedScope: captured)
            self.verificationID = nil; retryAt = nil
        } catch { if captured == scope { message = error.localizedDescription } }
    }
    func purchase(_ product: Product, account: AccountStore) async {
        guard !isPurchasing, let token = status?.appAccountToken, status?.userID == account.session?.user.id else { return }
        let captured = scope
        isPurchasing = true; message = nil
        defer { if scope == captured { isPurchasing = false } }
        do {
            switch try await product.purchase(options: [.appAccountToken(token)]) {
            case .success(let result): try await confirm(result, account: account, captured: captured)
            case .pending: if scope == captured { message = "购买等待确认，确认后会自动同步权益。" }
            case .userCancelled: break
            @unknown default: break
            }
        } catch { if scope == captured { message = error.localizedDescription } }
    }
    private func confirm(_ result: VerificationResult<StoreKit.Transaction>, account: AccountStore, captured: String) async throws {
        guard captured == scope, Self.key(account) == captured else { throw CancellationError() }
        guard case .verified(let transaction) = result else { throw APIError.validation("Apple 购买验证未通过，请稍后恢复购买。") }
        guard transaction.appAccountToken == status?.appAccountToken,
              plans.contains(where: { $0.productID == transaction.productID }) else { return }
        struct Body: Encodable { let signed_transaction: String }
        let bytes = try await account.client.request("membership/apple/transactions", method: "POST",
            body: JSONEncoder().encode(Body(signed_transaction: result.jwsRepresentation)), authenticated: true)
        try accept(bytes, account: account, capturedScope: captured)
        await transaction.finish()
    }
    func restore(_ account: AccountStore) async {
        guard !isPurchasing, status?.storeAvailable == true else { return }
        let captured = scope
        isPurchasing = true; message = nil
        defer { if scope == captured { isPurchasing = false } }
        do {
            try await AppStore.sync()
            for await result in StoreKit.Transaction.all {
                guard captured == scope, Self.key(account) == captured else { return }
                try await confirm(result, account: account, captured: captured)
            }
            await refresh(account)
        } catch { if captured == scope { message = error.localizedDescription } }
    }
    func observeTransactions(_ account: AccountStore) async {
        for await result in StoreKit.Transaction.updates {
            guard !Task.isCancelled else { return }
            let captured = scope
            do { try await confirm(result, account: account, captured: captured) }
            catch { if captured == scope { message = error.localizedDescription } }
        }
    }
}

struct MembershipLifecycle: ViewModifier {
    @ObservedObject var store: MembershipStore
    @ObservedObject var account: AccountStore
    @Environment(\.scenePhase) private var phase
    private var identity: String { "\(account.client.serviceID)|\(account.session?.user.id.description ?? "signed-out")" }
    func body(content: Content) -> some View {
        content
            .task(id: identity + "|\(phase == .active)") {
                store.bind(account)
                guard phase == .active, account.session != nil,
                      !ProcessInfo.processInfo.arguments.contains("-ui-testing") else { return }
                while !Task.isCancelled {
                    await store.refresh(account)
                    do { try await Task.sleep(for: .seconds(60)) } catch { return }
                }
            }
            .task(id: identity) {
                store.bind(account)
                guard account.session != nil, !ProcessInfo.processInfo.arguments.contains("-ui-testing") else { return }
                await store.observeTransactions(account)
            }
    }
}
