import APIClient
import Foundation
import Testing

@Suite
struct AIProcessingVersionAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-ai-111", refreshToken: "refresh-ai-111")

    private static let confirmedJSON = """
        {
          "ageConfirmedAt": "2026-11-13T09:00:00Z", "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02",
          "aiProcessingVersion": "2026-11-13"
        }
        """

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

    private static func appConfigJSON(agreements: String) -> String {
        """
        {
          "minSupportedVersion": "1.2.0", "latestVersion": "1.3.0", "updateMessage": null,
          "agreements": \(agreements),
          "policies": {
            "maxPhotosPerSession": 50, "thumbnailSeconds": 2.5, "maxActionSuggestions": 3, "maxRegenerations": 3,
            "manualTextMaxLength": 500, "actionContentMaxLength": 200, "actionRestoreSeconds": 600,
            "reviewPollMs": 2000, "localPhotoCacheDays": 30, "localPhotoCacheMB": 500,
            "reviewTimeStepMinutes": 30, "deletionReasonMaxLength": 200,
            "bookTitleMaxLength": 77, "bookAuthorMaxLength": 66, "reviewManualTextsMax": 10,
            "highlightEditMaxLength": 2000
          }
        }
        """
    }

    @Test(
        "AUTH-05 V12 APIService.confirmAgreements(_:)에 AI 버전 2026-11-13 → POST /me/agreements 본문 aiProcessingVersion 2026-11-13, termsVersion, privacyVersion, ageConfirmed true도 그대로"
    )
    func confirmSendsAIProcessingVersion() async throws {
        let fake = FakeTransport(replies: [.json(200, Self.confirmedJSON)])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        try await service.confirmAgreements(
            Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02", aiProcessingVersion: "2026-11-13"))

        let requests = fake.requests
        try #require(requests.count == 1)
        #expect(requests[0].method == .post)
        #expect(requests[0].path == "/me/agreements")
        #expect(jsonString(requests[0].body, "aiProcessingVersion") == "2026-11-13")
        #expect(jsonString(requests[0].body, "termsVersion") == "2026-10-01")
        #expect(jsonString(requests[0].body, "privacyVersion") == "2026-10-02")
        #expect(jsonBool(requests[0].body, "ageConfirmed") == true)
    }

    @Test(
        "AUTH-05 V12 GET /me 본문 agreements.aiProcessingVersion 2026-11-13 → me.agreements?.aiProcessingVersion 2026-11-13 / null → nil. 대조군: 키가 없는 옛 본문 → 읽기 성공, nil"
    )
    func meReadsAIProcessingVersion() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                Self.meJSON(
                    agreements: """
                        { "ageConfirmedAt": "2026-11-13T09:00:00Z", "termsVersion": "2026-10-01",
                          "privacyVersion": "2026-10-02", "aiProcessingVersion": "2026-11-13" }
                        """)),
            .json(
                200,
                Self.meJSON(
                    agreements: """
                        { "ageConfirmedAt": "2026-10-01T00:00:00Z", "termsVersion": "2026-10-01",
                          "privacyVersion": "2026-10-02", "aiProcessingVersion": null }
                        """)),
            .json(
                200,
                Self.meJSON(
                    agreements: """
                        { "ageConfirmedAt": "2026-10-01T00:00:00Z", "termsVersion": "2026-10-01",
                          "privacyVersion": "2026-10-02" }
                        """)),
        ])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        let agreed = try await service.me()
        #expect(agreed.agreements?.aiProcessingVersion == "2026-11-13")
        #expect(
            agreed.agreements
                == Agreements(
                    termsVersion: "2026-10-01", privacyVersion: "2026-10-02", aiProcessingVersion: "2026-11-13")
        )

        // null → nil
        let nullVersion = try await service.me()
        let nullAgreements = try #require(nullVersion.agreements)
        #expect(nullAgreements.aiProcessingVersion == nil)
        #expect(nullAgreements.termsVersion == "2026-10-01")
        #expect(nullAgreements.privacyVersion == "2026-10-02")

        // 대조군: 키가 없는 옛 본문
        let oldBody = try await service.me()
        let oldAgreements = try #require(oldBody.agreements)
        #expect(oldAgreements.aiProcessingVersion == nil)
        #expect(oldAgreements.termsVersion == "2026-10-01")
        #expect(oldAgreements.privacyVersion == "2026-10-02")
    }

    @Test(
        "AUTH-05 V12 GET /app-config 본문 agreements.aiProcessingVersion 2026-11-13 → config.agreements.aiProcessingVersion 2026-11-13. 대조군: 키가 없는 옛 본문 → 읽기 성공, nil"
    )
    func appConfigReadsAIProcessingVersion() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                Self.appConfigJSON(
                    agreements: """
                        { "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02", "aiProcessingVersion": "2026-11-13" }
                        """)),
            .json(
                200,
                Self.appConfigJSON(
                    agreements: """
                        { "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02" }
                        """)),
        ])
        let service = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: fake)

        let config = try await service.appConfig()
        #expect(config.agreements.aiProcessingVersion == "2026-11-13")
        #expect(
            config.agreements
                == Agreements(
                    termsVersion: "2026-10-01", privacyVersion: "2026-10-02", aiProcessingVersion: "2026-11-13")
        )

        // 대조군: 키가 없는 옛 본문
        let oldConfig = try await service.appConfig()
        #expect(oldConfig.agreements.aiProcessingVersion == nil)
        #expect(oldConfig.agreements.termsVersion == "2026-10-01")
        #expect(oldConfig.agreements.privacyVersion == "2026-10-02")
    }
}
