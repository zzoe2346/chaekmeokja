import APIClient
import Foundation
import Testing

@Suite
struct AppConfigReviewTimeStepTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!

    private static func appConfigJSON(step: String) -> String {
        """
        {
          "minSupportedVersion": "1.2.0", "latestVersion": "1.3.0", "updateMessage": null,
          "agreements": { "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02" },
          "policies": {
            "maxPhotosPerSession": 50, "thumbnailSeconds": 2.5, "maxActionSuggestions": 3, "maxRegenerations": 3,
            "manualTextMaxLength": 500, "actionContentMaxLength": 200, "actionRestoreSeconds": 600,
            "reviewPollMs": 2000, "localPhotoCacheDays": 30, "localPhotoCacheMB": 500,
            "reviewTimeStepMinutes": \(step), "deletionReasonMaxLength": 200,
            "bookTitleMaxLength": 77, "bookAuthorMaxLength": 66, "reviewManualTextsMax": 10,
            "highlightEditMaxLength": 2000
          }
        }
        """
    }

    @Test(
        "SET-01 V12 /app-config의 reviewTimeStepMinutes 30 → AppConfig.reviewTimeStepMinutes 30 / 15 → 15"
    )
    func appConfigReadsReviewTimeStep() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.appConfigJSON(step: "30")), .json(200, Self.appConfigJSON(step: "15")),
        ])
        let service = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: fake)

        let thirty = try await service.appConfig()
        let fifteen = try await service.appConfig()

        #expect(thirty.reviewTimeStepMinutes == 30)
        #expect(fifteen.reviewTimeStepMinutes == 15)
    }
}
