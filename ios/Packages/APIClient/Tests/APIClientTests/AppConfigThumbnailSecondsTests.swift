import APIClient
import Foundation
import Testing

@Suite
struct AppConfigThumbnailSecondsTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!

    /// P-CAP-01을 지우기 전 서버의 응답. `thumbnailSeconds`가 아직 들어 있다.
    private static let oldAppConfigJSON = """
        {
          "minSupportedVersion": "1.2.0", "latestVersion": "1.3.0", "updateMessage": null,
          "agreements": { "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02" },
          "policies": {
            "maxPhotosPerSession": 50, "thumbnailSeconds": 1.5, "blurWarnBelow": 0.3,
            "maxActionSuggestions": 3, "maxRegenerations": 3,
            "manualTextMaxLength": 500, "actionContentMaxLength": 200, "actionRestoreSeconds": 600,
            "reviewPollMs": 2000, "localPhotoCacheDays": 30, "localPhotoCacheMB": 500,
            "reviewTimeStepMinutes": 30, "deletionReasonMaxLength": 200,
            "bookTitleMaxLength": 77, "bookAuthorMaxLength": 66, "reviewManualTextsMax": 10,
            "highlightEditMaxLength": 2000
          }
        }
        """

    @Test("P-CAP-01 V13 thumbnailSeconds 1.5가 든 옛 응답 → 디코딩 성공, 다른 칸 그대로, AppConfig에 thumbnailSeconds 없음")
    func oldResponseWithThumbnailSecondsDecodes() async throws {
        let fake = FakeTransport(replies: [.json(200, Self.oldAppConfigJSON)])
        let service = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: fake)

        let config = try await service.appConfig()

        #expect(config.minSupportedVersion == "1.2.0")
        #expect(config.blurWarnBelow == 0.3)
        #expect(config.maxPhotosPerSession == 50)
        #expect(config.bookTitleMaxLength == 77)
        #expect(config.highlightEditMaxLength == 2000)

        // AppConfig의 저장 프로퍼티에 thumbnailSeconds가 없다. 대조군: blurWarnBelow는 있다
        let labels = Mirror(reflecting: config).children.compactMap(\.label)
        #expect(!labels.contains("thumbnailSeconds"))
        #expect(labels.contains("blurWarnBelow"))

        // 캐시로 쓰는 인코딩에도 thumbnailSeconds 키가 없다. 대조군: maxPhotosPerSession은 있다
        let encoded = try JSONEncoder().encode(config)
        let keys = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any]).keys
        #expect(!keys.contains("thumbnailSeconds"))
        #expect(keys.contains("maxPhotosPerSession"))
    }
}
