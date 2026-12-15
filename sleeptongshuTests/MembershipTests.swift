import XCTest
@testable import sleeptongshu

private final class MembershipTransport: URLProtocol {
    static var handler: ((URLRequest) throws -> (Int, Data))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            let (status, data) = try Self.handler!(request)
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status,
                httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data); client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}

private final class MembershipMemoryStorage: AccountSessionStorage {
    func load() throws -> SavedAccountSession? { nil }
    func save(_ value: SavedAccountSession) throws {}
    func clear() throws {}
}

@MainActor final class MembershipTests: XCTestCase {
    private var transport: URLSession!
    private var account: AccountStore!
    private var store: MembershipStore!
    private func status(active: Bool = true, plan: String = "lifetime", expiry: Double? = nil, user: Int = 7) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["active": active, "plan": plan, "expires_at": expiry as Any? ?? NSNull(),
            "source": "website", "user_id": user, "phone_verified": true, "has_phone": true,
            "app_account_token": "12345678-1234-1234-1234-123456789012", "store_available": false])
    }
    override func setUp() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MembershipTransport.self]
        transport = URLSession(configuration: config)
        let client = APIClient(configuration: APIConfiguration(baseURL: "https://member.example.test/api/v1"), session: transport)
        account = AccountStore(api: AccountAPI(client: client), storage: MembershipMemoryStorage())
        store = MembershipStore()
        MembershipTransport.handler = { [self] request in
            switch request.url!.lastPathComponent {
            case "login": return (200, Data(#"{"access_token":"synthetic-session","token_type":"bearer","expire_at":4070908800}"#.utf8))
            case "me" where request.url!.path.contains("auth"):
                return (200, Data(#"{"id":7,"username":"synthetic-member","email":"test@example.com","created_at":"2026-11-06T08:00:00Z"}"#.utf8))
            case "me":
                XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer synthetic-session")
                return (200, try status())
            case "plans": return (200, Data(#"{"items":[{"id":"month","title":"月卡","price":29,"days":30,"product_id":"synthetic.month"}]}"#.utf8))
            default: return (200, Data("{}".utf8))
            }
        }
        await account.login(email: "test@example.com", password: "synthetic-test-password", remember: false)
    }
    override func tearDown() async throws {
        transport.invalidateAndCancel(); MembershipTransport.handler = nil
    }
    func testVerifiedWebsiteLifetimeDecodesAndUnsupportedApplePurchasesStayDisabled() async {
        await store.refresh(account)
        XCTAssertTrue(store.status?.isActive == true)
        XCTAssertEqual(store.status?.title, "永久会员")
        XCTAssertEqual(store.plans.first?.price, 29)
        XCTAssertEqual(store.status?.storeAvailable, false)
        XCTAssertTrue(store.products.isEmpty)
    }
    func testSignoutClearsMembershipAndPreventsGuestRequests() async {
        await store.refresh(account)
        await account.signOut()
        store.bind(account)
        XCTAssertNil(store.status); XCTAssertTrue(store.plans.isEmpty)
        MembershipTransport.handler = { _ in XCTFail("Guest must not request membership"); return (200, Data()) }
        await store.refresh(account)
    }
    func testAnotherUsersStatusCannotBecomeCurrentMembership() async throws {
        MembershipTransport.handler = { [self] _ in (200, try status(user: 8)) }
        await store.refresh(account)
        XCTAssertNil(store.status)
    }
    func testExpiryAndRevocationAreNotTreatedAsActive() throws {
        let decoder = JSONDecoder()
        XCTAssertFalse(try decoder.decode(MembershipStatus.self, from: status(active: false)).isActive)
        XCTAssertFalse(try decoder.decode(MembershipStatus.self, from: status(plan: "month", expiry: 1)).isActive)
        XCTAssertTrue(try decoder.decode(MembershipStatus.self, from: status(plan: "year", expiry: 4070908800)).isActive)
    }
    func testWebsitePaidSeriesScopePreservesFreeLessonArticlesAndTools() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "ClassroomCatalog", withExtension: "json"))
        let items = try JSONDecoder().decode([ClassroomItem].self, from: Data(contentsOf: url))
        XCTAssertEqual(items.filter(\.requiresMembership).map(\.id).sorted(),
            ["course-l2", "course-l3", "course-l4", "course-l5", "cbti-video", "sleep-harm-video"].sorted())
        XCTAssertFalse(try XCTUnwrap(items.first { $0.id == "course-l1" }).requiresMembership)
        XCTAssertTrue(items.filter { $0.kind == "article" || $0.kind == "product" }.allSatisfy { !$0.requiresMembership })
    }
}
