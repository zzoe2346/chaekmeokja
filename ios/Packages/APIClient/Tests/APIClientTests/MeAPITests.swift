import APIClient
import Foundation
import Testing

@Suite
struct MeAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-me-111", refreshToken: "refresh-me-111")

    private static func meJSON(agreements: String) -> String {
        """
        {
          "agreements": \(agreements),
          "emailMasked": "ch***@example.com",
          "id": "usr_01HZXK",
          "onboarding": { "notificationAsked": false },
          "providers": ["apple"],
          "settings": { "hidePreview": false, "reviewEnabled": true, "reviewTime": null, "timeZone": null }
        }
        """
    }

    private static let agreementsJSON = """
        { "ageConfirmedAt": "2026-10-01T00:00:00Z", "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02" }
        """

    @Test(
        "AUTH-04 V11 APIService.me()에 GET /me 200 → agreements의 termsVersion, privacyVersion이 응답 값. 대조군: agreements null → nil"
    )
    func meMapsAgreements() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.meJSON(agreements: Self.agreementsJSON)),
            .json(200, Self.meJSON(agreements: "null")),
        ])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        let confirmed = try await service.me()
        #expect(confirmed.agreements == Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02"))

        let requests = fake.requests
        try #require(requests.count == 1)
        #expect(requests[0].operationID == "meMe")
        #expect(requests[0].method == .get)
        #expect(requests[0].path == "/me")
        #expect(requests[0].header("Authorization") == "Bearer access-me-111")

        // 대조군: agreements null
        let newUser = try await service.me()
        #expect(newUser.agreements == nil)
    }

    @Test("AUTH-02 V16 APIService.me()가 연결 실패 → APIError.network")
    func meOfflineThrowsNetwork() async {
        let fake = FakeTransport(replies: [.failure(URLError(.notConnectedToInternet))])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        await #expect(throws: APIError.network(.notConnectedToInternet)) {
            try await service.me()
        }
    }

    @Test("AUTH-02 V17 저장한 토큰 없음 → APIService.me()가 APIError.loggedOut, 서버 호출 0번")
    func meWithoutTokensThrowsLoggedOut() async {
        let fake = FakeTransport()
        let service = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: fake)

        await #expect(throws: APIError.loggedOut) {
            try await service.me()
        }
        #expect(fake.callCount == 0)
    }
}
