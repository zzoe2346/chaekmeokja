import APIClient
import Foundation
import Testing

@Suite
struct SettingsAskedTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-asked-333", refreshToken: "refresh-asked-333")

    private static let me = """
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

    private static func sentBody(_ change: SettingsChange) async throws -> [String: Any] {
        let fake = FakeTransport(replies: [.json(200, Self.me)])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        _ = try await service.updateSettings(change)

        let requests = fake.requests
        try #require(requests.count == 1)
        #expect(requests[0].method == .patch)
        #expect(requests[0].path == "/me/settings")
        return try Self.bodyObject(requests[0])
    }

    @Test(
        "SET-01 V37 SettingsChange(hidePreview: true) 본문 → {\"hidePreview\": true}만 / SettingsChange(notificationAsked: true) → {\"notificationAsked\": true}만"
    )
    func onlySetKeysAreSent() async throws {
        let hide = try await Self.sentBody(SettingsChange(hidePreview: true))
        #expect(Set(hide.keys) == ["hidePreview"])
        #expect(hide["hidePreview"] as? Bool == true)

        let asked = try await Self.sentBody(SettingsChange(notificationAsked: true))
        #expect(Set(asked.keys) == ["notificationAsked"])
        #expect(asked["notificationAsked"] as? Bool == true)
    }
}
