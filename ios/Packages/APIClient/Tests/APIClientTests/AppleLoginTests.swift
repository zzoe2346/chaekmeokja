import APIClient
import Foundation
import Testing

@Suite
struct AppleLoginTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!

    private static let loginJSON = """
        {
          "accessToken": "access-apple-111",
          "expiresIn": 3600,
          "isNewUser": true,
          "refreshToken": "refresh-apple-111",
          "user": {
            "emailMasked": "ch***@example.com",
            "id": "usr_01HZXK",
            "providers": ["apple"]
          }
        }
        """

    @Test(
        "AUTH-01 V7 login(apple:) → POST /auth/apple/login 본문 token, authorizationCode가 넘긴 값, nonce가 넘긴 원래 값. 200 뒤 받은 토큰 저장"
    )
    func loginSendsAppleCredential() async throws {
        let fake = FakeTransport(replies: [.json(200, Self.loginJSON)])
        let store = InMemoryTokenStore()
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)
        let credential = AppleCredential(
            identityToken: "apple-identity-token-abc",
            authorizationCode: "apple-auth-code-xyz",
            nonce: "raw-nonce-7f3a"
        )

        try await service.login(apple: credential)

        let requests = fake.requests
        try #require(requests.count == 1)
        #expect(requests[0].operationID == "authLogin")
        #expect(requests[0].method == .post)
        #expect(requests[0].path == "/auth/apple/login")
        #expect(jsonString(requests[0].body, "token") == "apple-identity-token-abc")
        #expect(jsonString(requests[0].body, "authorizationCode") == "apple-auth-code-xyz")
        #expect(jsonString(requests[0].body, "nonce") == "raw-nonce-7f3a")
        #expect(store.load() == Tokens(accessToken: "access-apple-111", refreshToken: "refresh-apple-111"))
    }
}
