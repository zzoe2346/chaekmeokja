import APIClient
import Foundation
import Testing

@Suite
struct SessionTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let oldTokens = Tokens(accessToken: "access-old-111", refreshToken: "refresh-old-111")
    private static let appleIdentityToken = "apple-identity-token-abc"

    private static let loginJSON = """
        {
          "accessToken": "access-login-111",
          "expiresIn": 3600,
          "isNewUser": false,
          "refreshToken": "refresh-login-111",
          "user": {
            "emailMasked": "ch***@example.com",
            "id": "usr_01HZXK",
            "providers": ["apple"]
          }
        }
        """

    private static let providerInvalidJSON = #"{"code":"PROVIDER_TOKEN_INVALID","message":"Apple 로그인을 다시 해 주세요"}"#
    private static let unauthorizedJSON = #"{"code":"UNAUTHORIZED","message":"로그인이 필요해요"}"#
    private static let internalJSON = #"{"code":"INTERNAL","message":"잠시 뒤 다시 해 주세요"}"#

    private static let refreshJSON = """
        { "accessToken": "access-new-222", "expiresIn": 3600, "refreshToken": "refresh-new-222" }
        """

    private static func refreshCount(_ fake: FakeTransport) -> Int {
        fake.requests.filter { $0.operationID == "authRefresh" }.count
    }

    @Test(
        "IOS-16 V14 login(appleIdentityToken:)에 가짜 전송이 토큰 응답 200 → POST /auth/apple/login(operationId authLogin) 본문 token이 넘긴 값, 저장소에 받은 액세스·리프레시 토큰. 대조군: 401 PROVIDER_TOKEN_INVALID → 저장소는 빈 채, APIError.server"
    )
    func loginSavesTokens() async throws {
        let fake = FakeTransport(replies: [.json(200, Self.loginJSON)])
        let store = InMemoryTokenStore()
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)

        let error = await loginError(service, appleIdentityToken: Self.appleIdentityToken)

        #expect(error == nil)
        let requests = fake.requests
        try #require(requests.count == 1)
        #expect(requests[0].operationID == "authLogin")
        #expect(requests[0].method == .post)
        #expect(requests[0].path == "/auth/apple/login")
        #expect(jsonString(requests[0].body, "token") == "apple-identity-token-abc")
        #expect(store.load() == Tokens(accessToken: "access-login-111", refreshToken: "refresh-login-111"))

        // 대조군: 401 PROVIDER_TOKEN_INVALID
        let rejectingFake = FakeTransport(replies: [.json(401, Self.providerInvalidJSON)])
        let emptyStore = InMemoryTokenStore()
        let rejectingService = APIService(baseURL: Self.baseURL, tokenStore: emptyStore, transport: rejectingFake)

        let rejected = await loginError(rejectingService, appleIdentityToken: Self.appleIdentityToken)

        #expect(
            rejected
                == .server(status: 401, code: "PROVIDER_TOKEN_INVALID", message: "Apple 로그인을 다시 해 주세요")
        )
        #expect(emptyStore.load() == nil)
        #expect(rejectingFake.requests.first?.operationID == "authLogin")
    }

    @Test(
        "IOS-16 V15 logout() → POST /auth/logout 본문 refreshToken이 저장한 값, 헤더에 액세스 토큰, 204 뒤 저장소가 빈다. 서버가 연결 실패이거나 500이어도 저장소는 비고 에러 없이 끝난다. 저장한 토큰이 없으면 서버 호출 0번"
    )
    func logoutClearsTokens() async throws {
        // 204
        let fake = FakeTransport(replies: [.empty(204)])
        let store = InMemoryTokenStore(tokens: Self.oldTokens)
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)

        await service.logout()

        let requests = fake.requests
        try #require(requests.count == 1)
        #expect(requests[0].operationID == "authLogout")
        #expect(requests[0].method == .post)
        #expect(requests[0].path == "/auth/logout")
        #expect(jsonString(requests[0].body, "refreshToken") == "refresh-old-111")
        #expect(requests[0].header("Authorization") == "Bearer access-old-111")
        #expect(store.load() == nil)

        // 연결 실패
        let offlineFake = FakeTransport(replies: [.failure(URLError(.notConnectedToInternet))])
        let offlineStore = InMemoryTokenStore(tokens: Self.oldTokens)
        let offlineService = APIService(baseURL: Self.baseURL, tokenStore: offlineStore, transport: offlineFake)

        await offlineService.logout()

        #expect(offlineFake.requests.first?.operationID == "authLogout")
        #expect(offlineStore.load() == nil)

        // 500
        let failingFake = FakeTransport(replies: [.json(500, Self.internalJSON)])
        let failingStore = InMemoryTokenStore(tokens: Self.oldTokens)
        let failingService = APIService(baseURL: Self.baseURL, tokenStore: failingStore, transport: failingFake)

        await failingService.logout()

        #expect(failingFake.requests.first?.operationID == "authLogout")
        #expect(failingStore.load() == nil)

        // 저장한 토큰 없음
        let idleFake = FakeTransport(replies: [.empty(204)])
        let idleStore = InMemoryTokenStore()
        let idleService = APIService(baseURL: Self.baseURL, tokenStore: idleStore, transport: idleFake)

        await idleService.logout()

        #expect(idleFake.callCount == 0)
        #expect(idleStore.load() == nil)
    }

    @Test(
        "IOS-16 V22 logout() 첫 응답 401 UNAUTHORIZED, 갱신 200 → 다시 보낸 POST /auth/logout 본문 refreshToken이 갱신으로 받은 새 값(옛 값 아님), 204 뒤 저장소 빔. 대조군: 액세스 토큰이 유효하면 갱신 0번, 본문은 저장한 값"
    )
    func logoutRetryUsesRefreshedToken() async throws {
        let fake = FakeTransport(replies: [
            .json(401, Self.unauthorizedJSON),
            .json(200, Self.refreshJSON),
            .empty(204),
        ])
        let store = InMemoryTokenStore(tokens: Self.oldTokens)
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)

        await service.logout()

        let requests = fake.requests
        #expect(requests.map(\.operationID) == ["authLogout", "authRefresh", "authLogout"])
        try #require(requests.count == 3)
        #expect(jsonString(requests[0].body, "refreshToken") == "refresh-old-111")
        let retried = requests[2]
        #expect(jsonString(retried.body, "refreshToken") == "refresh-new-222")
        #expect(jsonString(retried.body, "refreshToken") != "refresh-old-111")
        #expect(retried.header("Authorization") == "Bearer access-new-222")
        #expect(store.load() == nil)

        // 대조군: 액세스 토큰이 유효함 → 갱신 0번, 본문은 저장한 값
        let validFake = FakeTransport(replies: [.empty(204)])
        let validStore = InMemoryTokenStore(tokens: Self.oldTokens)
        let validService = APIService(baseURL: Self.baseURL, tokenStore: validStore, transport: validFake)

        await validService.logout()

        #expect(validFake.requests.map(\.operationID) == ["authLogout"])
        #expect(Self.refreshCount(validFake) == 0)
        #expect(jsonString(validFake.requests.first?.body, "refreshToken") == "refresh-old-111")
        #expect(validStore.load() == nil)
    }
}
