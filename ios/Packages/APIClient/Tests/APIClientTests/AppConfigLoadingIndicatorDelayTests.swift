import APIClient
import Foundation
import Testing

/// `/app-config`의 로딩 돌림표 지연(SEO-212, 서버 SEO-217). 1초는 코드에 박지 않고 서버 설정에서 받는다.
@Suite
struct AppConfigLoadingIndicatorDelayTests {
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
                "highlightEditMaxLength": 2000, "feelingMemoMaxLength": 500\(tail)
              }
            }
            """
    }

    /// 이 칸이 생기기 전 앱이 기기에 남긴 `AppConfig` 캐시.
    private static let oldCacheJSON = """
        {
          "minSupportedVersion": "1.2.0",
          "agreements": { "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02" },
          "bookTitleMaxLength": 77, "bookAuthorMaxLength": 66,
          "highlightEditMaxLength": 2000, "feelingMemoMaxLength": 500
        }
        """

    @Test(
        "/app-config의 loadingIndicatorDelayMs 1000 → loadingIndicatorDelayMs 1000, loadingIndicatorDelay 1초 / 250 → 250ms. 대조군: 칸 없는 옛 서버 → 둘 다 nil, 다른 칸 그대로"
    )
    func appConfigReadsLoadingIndicatorDelay() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.appConfigJSON(extra: #""loadingIndicatorDelayMs": 1000"#)),
            .json(200, Self.appConfigJSON(extra: #""loadingIndicatorDelayMs": 250"#)),
            .json(200, Self.appConfigJSON(extra: nil)),
        ])
        let service = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: fake)

        let server = try await service.appConfig()
        #expect(server.loadingIndicatorDelayMs == 1000)
        #expect(server.loadingIndicatorDelay == .seconds(1))
        #expect(server.feelingMemoMaxLength == 500)

        let short = try await service.appConfig()
        #expect(short.loadingIndicatorDelayMs == 250)
        #expect(short.loadingIndicatorDelay == .milliseconds(250))

        // 대조군: 칸 없는 옛 서버
        let old = try await service.appConfig()
        #expect(old.loadingIndicatorDelayMs == nil)
        #expect(old.loadingIndicatorDelay == nil)
        #expect(old.minSupportedVersion == "1.2.0")
        #expect(old.bookTitleMaxLength == 77)
        #expect(old.highlightEditMaxLength == 2000)
        #expect(old.feelingMemoMaxLength == 500)
    }

    @Test(
        "칸 없는 옛 AppConfig 캐시를 JSONDecoder로 읽음 → 실패하지 않고 loadingIndicatorDelayMs·loadingIndicatorDelay nil, 다른 칸 그대로. 대조군: 1000을 받은 설정을 캐시로 썼다 읽음 → 1000, 1초"
    )
    func oldCacheDecodesWithoutDelay() async throws {
        let old = try JSONDecoder().decode(AppConfig.self, from: Data(Self.oldCacheJSON.utf8))

        #expect(old.loadingIndicatorDelayMs == nil)
        #expect(old.loadingIndicatorDelay == nil)
        #expect(old.minSupportedVersion == "1.2.0")
        #expect(old.agreements.termsVersion == "2026-10-01")
        #expect(old.bookTitleMaxLength == 77)
        #expect(old.feelingMemoMaxLength == 500)

        // 대조군: 받은 값을 캐시로 썼다 다시 읽음
        let fake = FakeTransport(replies: [
            .json(200, Self.appConfigJSON(extra: #""loadingIndicatorDelayMs": 1000"#))
        ])
        let service = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: fake)
        let fetched = try await service.appConfig()

        let cached = try JSONDecoder().decode(AppConfig.self, from: JSONEncoder().encode(fetched))

        #expect(cached.loadingIndicatorDelayMs == 1000)
        #expect(cached.loadingIndicatorDelay == .seconds(1))
    }
}
