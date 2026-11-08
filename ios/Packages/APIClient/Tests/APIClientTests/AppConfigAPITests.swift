import APIClient
import Foundation
import Testing

@Suite
struct AppConfigAPITests {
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

    @Test(
        "IOS-17 V4 APIService.appConfig()에 GET /app-config 200 → minSupportedVersion, agreements, bookTitleMaxLength, bookAuthorMaxLength가 응답 값, 인증 헤더 없음. 대조군: 연결 실패 → APIError.network"
    )
    func appConfigMapsResponse() async throws {
        let fake = FakeTransport(replies: [.json(200, Self.appConfigJSON)])
        let service = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: fake)

        let config = try await service.appConfig()

        #expect(config.minSupportedVersion == "1.2.0")
        #expect(config.agreements == Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02"))
        #expect(config.bookTitleMaxLength == 77)
        #expect(config.bookAuthorMaxLength == 66)
        let requests = fake.requests
        try #require(requests.count == 1)
        #expect(requests[0].operationID == "appConfigGet")
        #expect(requests[0].method == .get)
        #expect(requests[0].path == "/app-config")
        #expect(requests[0].header("Authorization") == nil)

        // 대조군: 연결 실패
        let offline = FakeTransport(replies: [.failure(URLError(.notConnectedToInternet))])
        let offlineService = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: offline)

        await #expect(throws: APIError.network(.notConnectedToInternet)) {
            try await offlineService.appConfig()
        }
    }
}
