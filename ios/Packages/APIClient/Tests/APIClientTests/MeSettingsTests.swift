import APIClient
import Foundation
import Testing

@Suite
struct MeSettingsTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-settings-111", refreshToken: "refresh-settings-111")

    private static func meJSON(
        providers: String,
        emailMasked: String,
        reviewEnabled: Bool,
        reviewTime: String,
        hidePreview: Bool
    ) -> String {
        """
        {
          "agreements": null,
          "emailMasked": \(emailMasked),
          "id": "usr_01HZXK",
          "onboarding": { "notificationAsked": false },
          "providers": \(providers),
          "settings": { "hidePreview": \(hidePreview), "reviewEnabled": \(reviewEnabled), "reviewTime": \(reviewTime), "timeZone": "Asia/Seoul" }
        }
        """
    }

    @Test(
        "SET-03 V2 APIService.me()에 GET /me providers [\"apple\"], emailMasked \"ab***@icloud.com\" → providers와 그 이메일 / emailMasked null → nil"
    )
    func meMapsProvidersAndMaskedEmail() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                Self.meJSON(
                    providers: "[\"apple\"]", emailMasked: "\"ab***@icloud.com\"",
                    reviewEnabled: true, reviewTime: "\"21:00\"", hidePreview: false)),
            .json(
                200,
                Self.meJSON(
                    providers: "[\"apple\"]", emailMasked: "null",
                    reviewEnabled: true, reviewTime: "\"21:00\"", hidePreview: false)),
        ])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        let withEmail = try await service.me()
        #expect(withEmail.providers == ["apple"])
        #expect(withEmail.emailMasked == "ab***@icloud.com")

        // 이메일 없음
        let withoutEmail = try await service.me()
        #expect(withoutEmail.providers == ["apple"])
        #expect(withoutEmail.emailMasked == nil)
    }

    @Test("SET-03 V2b APIService.me()에 providers [\"google\"] → providers [\"google\"]")
    func meMapsOtherProvider() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                Self.meJSON(
                    providers: "[\"google\"]", emailMasked: "null",
                    reviewEnabled: false, reviewTime: "\"21:00\"", hidePreview: false))
        ])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        let me = try await service.me()
        #expect(me.providers == ["google"])
    }

    @Test(
        "SET-01 V3 APIService.me()에 reviewEnabled true, reviewTime \"21:00\", hidePreview false → settings가 그 값 / reviewTime \"00:30\", reviewEnabled false, hidePreview true → 그 값"
    )
    func meMapsSettings() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                Self.meJSON(
                    providers: "[\"apple\"]", emailMasked: "null",
                    reviewEnabled: true, reviewTime: "\"21:00\"", hidePreview: false)),
            .json(
                200,
                Self.meJSON(
                    providers: "[\"apple\"]", emailMasked: "null",
                    reviewEnabled: false, reviewTime: "\"00:30\"", hidePreview: true)),
        ])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        let evening = try await service.me()
        #expect(evening.settings == UserSettings(reviewEnabled: true, reviewTime: "21:00", hidePreview: false))

        let midnight = try await service.me()
        #expect(midnight.settings == UserSettings(reviewEnabled: false, reviewTime: "00:30", hidePreview: true))

        let requests = fake.requests
        try #require(requests.count == 2)
        #expect(requests[0].method == .get)
        #expect(requests[0].path == "/me")
    }
}
