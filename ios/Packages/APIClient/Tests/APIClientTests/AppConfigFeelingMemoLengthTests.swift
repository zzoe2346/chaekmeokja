import APIClient
import Foundation
import Testing

/// `/app-config`의 한 줄 감상 글자 수 상한(SEO-207, 서버 SEO-214).
@Suite
struct AppConfigFeelingMemoLengthTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!

    /// `policies`에 `extra`(앞에 쉼표 없이 칸 하나 이상)를 더한 `/app-config` 본문.
    private static func appConfigJSON(extra: String?) -> String {
        let tail = extra.map { ", \($0)" } ?? ""
        return """
            {
              "minSupportedVersion": "1.2.0", "latestVersion": "1.3.0", "updateMessage": null,
              "agreements": { "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02" },
              "policies": {
                "maxPhotosPerSession": 50, "maxActionSuggestions": 3, "maxRegenerations": 3,
                "manualTextMaxLength": 500, "actionContentMaxLength": 200, "actionRestoreSeconds": 600,
                "reviewPollMs": 2000, "localPhotoCacheDays": 30, "localPhotoCacheMB": 500,
                "reviewTimeStepMinutes": 30, "deletionReasonMaxLength": 200,
                "bookTitleMaxLength": 77, "bookAuthorMaxLength": 66, "reviewManualTextsMax": 10,
                "highlightEditMaxLength": 2000\(tail)
              }
            }
            """
    }

    @Test(
        "SEO-207 V9 /app-config의 feelingMemoMaxLength 500 → AppConfig.feelingMemoMaxLength 500 / 10 → 10 / 칸 없는 옛 서버 → nil(실패하지 않음)"
    )
    func appConfigReadsFeelingMemoMaxLength() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.appConfigJSON(extra: #""feelingMemoMaxLength": 500"#)),
            .json(200, Self.appConfigJSON(extra: #""feelingMemoMaxLength": 10"#)),
            .json(200, Self.appConfigJSON(extra: nil)),
        ])
        let service = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: fake)

        let server = try await service.appConfig()
        #expect(server.feelingMemoMaxLength == 500)
        #expect(server.highlightEditMaxLength == 2000)

        let small = try await service.appConfig()
        #expect(small.feelingMemoMaxLength == 10)

        let old = try await service.appConfig()
        #expect(old.feelingMemoMaxLength == nil)
        #expect(old.bookTitleMaxLength == 77)
    }
}
