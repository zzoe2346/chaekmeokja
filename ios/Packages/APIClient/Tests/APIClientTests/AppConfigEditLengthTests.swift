import APIClient
import Foundation
import Testing

@Suite
struct AppConfigEditLengthTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!

    private static let appConfigJSON = """
        {
          "minSupportedVersion": "1.2.0", "latestVersion": "1.3.0", "updateMessage": null,
          "agreements": { "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02" },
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

    @Test("MY-05 V62 /app-config의 highlightEditMaxLength 2000 → AppConfig.highlightEditMaxLength 2000")
    func appConfigReadsEditMaxLength() async throws {
        let fake = FakeTransport(replies: [.json(200, Self.appConfigJSON)])
        let service = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: fake)

        let config = try await service.appConfig()

        #expect(config.highlightEditMaxLength == 2000)
        #expect(config.bookTitleMaxLength == 77)
    }
}
