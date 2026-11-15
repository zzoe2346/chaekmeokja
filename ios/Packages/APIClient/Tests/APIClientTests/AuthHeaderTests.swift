import APIClient
import Foundation
import Testing

@Suite
struct AuthHeaderTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let storedTokens = Tokens(accessToken: "access-stored-111", refreshToken: "refresh-stored-111")

    private static let meJSON = """
        {
          "id": "usr_01HZXK",
          "agreements": {
            "ageConfirmedAt": "2026-11-01T00:00:00Z",
            "agreedAt": "2026-11-01T00:00:00Z",
            "privacyVersion": "2026-10-30",
            "termsVersion": "2026-10-30"
          },
          "emailMasked": "ch***@example.com",
          "onboarding": { "notificationAsked": false },
          "providers": ["apple"],
          "settings": {
            "hidePreview": false,
            "reviewEnabled": true,
            "reviewTime": "21:00",
            "timeZone": "Asia/Seoul"
          }
        }
        """

    private static let refreshJSON = """
        { "accessToken": "access-new-222", "expiresIn": 3600, "refreshToken": "refresh-new-222" }
        """

    private static let appConfigJSON = """
        {
          "agreements": { "privacyVersion": "2026-10-30", "termsVersion": "2026-10-30" },
          "latestVersion": "1.0.0",
          "minSupportedVersion": "1.0.0",
          "policies": {
            "actionContentMaxLength": 200,
            "actionRestoreSeconds": 5,
            "bookAuthorMaxLength": 100,
            "bookTitleMaxLength": 200,
            "deletionReasonMaxLength": 500,
            "highlightEditMaxLength": 1000,
            "localPhotoCacheDays": 30,
            "localPhotoCacheMB": 500,
            "manualTextMaxLength": 1000,
            "maxActionSuggestions": 3,
            "maxPhotosPerSession": 30,
            "maxRegenerations": 2,
            "reviewManualTextsMax": 5,
            "reviewPollMs": 2000,
            "reviewTimeStepMinutes": 30,
            "thumbnailSeconds": 1.5
          },
          "updateMessage": null
        }
        """

    @Test(
        "IOS-12 V4 토큰을 저장한 뒤 GET /me에는 Authorization: Bearer <저장한 액세스 토큰>, POST /auth/refresh와 GET /app-config에는 Authorization 헤더가 없다"
    )
    func bearerOnlyOnProtectedCalls() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.meJSON),
            .json(200, Self.refreshJSON),
            .json(200, Self.appConfigJSON),
        ])
        let store = InMemoryTokenStore(tokens: Self.storedTokens)
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)

        _ = try await service.client.meMe()
        _ = try await service.client.authRefresh(body: .json(.init(refreshToken: "refresh-stored-111")))
        _ = try await service.client.appConfigGet()

        let requests = fake.requests
        try #require(requests.count == 3)

        #expect(requests[0].operationID == "meMe")
        #expect(requests[0].header("Authorization") == "Bearer access-stored-111")

        #expect(requests[1].operationID == "authRefresh")
        #expect(requests[1].header("Authorization") == nil)

        #expect(requests[2].operationID == "appConfigGet")
        #expect(requests[2].header("Authorization") == nil)
    }

    @Test("IOS-12 V5 저장한 토큰이 없을 때 GET /me는 서버로 보내지 않고 APIError.loggedOut, 가짜 전송 호출 0번")
    func noTokenMeansLoggedOut() async throws {
        let fake = FakeTransport(replies: [.json(200, Self.meJSON)])
        let service = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: fake)

        var thrown: APIError?
        do {
            _ = try await service.client.meMe()
        } catch {
            thrown = APIError.from(error)
        }

        #expect(thrown == .loggedOut)
        #expect(fake.callCount == 0)
    }
}
