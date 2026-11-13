import APIClient
import Foundation
import Testing

@Suite
struct AppConfigClientOcrTests {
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
            "highlightEditMaxLength": 2000,
            "photoClientOcrMaxBytes": 262144, "photoClientOcrMaxLines": 300,
            "photoClientOcrMaxWordsPerLine": 120, "photoClientOcrMaxLineChars": 500,
            "bookDetailShortSessionSeconds": 60
          }
        }
        """

    /// 상한 넷이 없는 옛 응답.
    private static let oldAppConfigJSON = """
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

    @Test(
        "CAP-08 V8 QA10-10 app-config policies의 photoClientOcrMaxBytes·MaxLines·MaxWordsPerLine·MaxLineChars·bookDetailShortSessionSeconds → AppConfig 같은 칸 / 옛 응답 nil"
    )
    func appConfigReadsClientOcrLimits() async throws {
        let fake = FakeTransport(replies: [.json(200, Self.appConfigJSON), .json(200, Self.oldAppConfigJSON)])
        let service = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: fake)

        let config = try await service.appConfig()

        #expect(config.photoClientOcrMaxBytes == 262_144)
        #expect(config.photoClientOcrMaxLines == 300)
        #expect(config.photoClientOcrMaxWordsPerLine == 120)
        #expect(config.photoClientOcrMaxLineChars == 500)
        #expect(config.bookDetailShortSessionSeconds == 60)

        // 대조: 칸이 없는 옛 응답
        let old = try await service.appConfig()

        #expect(old.photoClientOcrMaxBytes == nil)
        #expect(old.photoClientOcrMaxLines == nil)
        #expect(old.photoClientOcrMaxWordsPerLine == nil)
        #expect(old.photoClientOcrMaxLineChars == nil)
        #expect(old.bookDetailShortSessionSeconds == nil)
        #expect(old.bookTitleMaxLength == 77)
        #expect(fake.callCount == 2)
    }
}
