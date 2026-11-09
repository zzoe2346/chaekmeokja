import APIClient
import Foundation
import Testing

@Suite
struct SettingsUpdateTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-settings-222", refreshToken: "refresh-settings-222")

    private static let meAfterHide = """
        {
          "agreements": null,
          "emailMasked": "ab***@icloud.com",
          "id": "usr_01HZXK",
          "onboarding": { "notificationAsked": true },
          "providers": ["apple"],
          "settings": { "hidePreview": true, "reviewEnabled": true, "reviewTime": "21:00", "timeZone": "Asia/Seoul" }
        }
        """

    private static func bodyObject(_ request: RecordedRequest) throws -> [String: Any] {
        let data = try #require(request.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test(
        "SET-02 V14 APIService.updateSettings(hidePreview: true) → PATCH /me/settings 본문 {\"hidePreview\": true}만, 응답 settings를 돌려준다"
    )
    func hidePreviewSendsOnlyThatKey() async throws {
        let fake = FakeTransport(replies: [.json(200, Self.meAfterHide)])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        let settings = try await service.updateSettings(SettingsChange(hidePreview: true))

        #expect(settings == UserSettings(reviewEnabled: true, reviewTime: "21:00", hidePreview: true))

        let requests = fake.requests
        try #require(requests.count == 1)
        #expect(requests[0].method == .patch)
        #expect(requests[0].path == "/me/settings")

        let body = try Self.bodyObject(requests[0])
        #expect(Set(body.keys) == ["hidePreview"])
        #expect(body["hidePreview"] as? Bool == true)
    }
}
