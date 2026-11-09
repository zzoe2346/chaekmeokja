import APIClient
import Foundation
import Testing

@Suite
struct ActionDetailAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-detail-111", refreshToken: "refresh-detail-111")

    private static func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    private static func service(_ fake: FakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    private static func errorJSON(code: String, message: String) -> String {
        """
        { "code": "\(code)", "message": "\(message)", "details": null }
        """
    }

    private static let appConfigJSON = """
        {
          "minSupportedVersion": "1.2.0", "latestVersion": "1.3.0", "updateMessage": null,
          "agreements": { "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02" },
          "policies": {
            "maxPhotosPerSession": 50, "thumbnailSeconds": 2.5, "maxActionSuggestions": 3, "maxRegenerations": 3,
            "manualTextMaxLength": 500, "actionContentMaxLength": 140, "actionRestoreSeconds": 600,
            "reviewPollMs": 2000, "localPhotoCacheDays": 30, "localPhotoCacheMB": 500,
            "reviewTimeStepMinutes": 30, "deletionReasonMaxLength": 200,
            "bookTitleMaxLength": 77, "bookAuthorMaxLength": 66, "reviewManualTextsMax": 10,
            "highlightEditMaxLength": 2000
          }
        }
        """

    @Test(
        "MY-07 V14 ActionsAPI.actionDetail(id:) → GET /actions/{id}, 200 → Action(출처 문장·책 제목·쪽, page null, deleted 출처)"
    )
    func detailSendsGetAndDecodes() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                """
                {
                  "id": "act_1", "content": "오늘 2분만 읽기", "status": "done",
                  "savedAt": "2026-10-24T03:00:00Z", "doneAt": "2026-11-05T03:00:00Z",
                  "sources": [
                    { "highlightId": "hl_1", "text": "작은 습관이 큰 차이를 만든다", "bookTitle": "아주 작은 습관의 힘",
                      "page": 132, "deleted": false },
                    { "highlightId": "hl_2", "text": "환경이 행동을 만든다", "bookTitle": "아주 작은 습관의 힘",
                      "page": null, "deleted": false },
                    { "highlightId": null, "text": null, "bookTitle": "데미안", "page": 7, "deleted": true }
                  ]
                }
                """
            )
        ])
        let service = Self.service(fake)

        let action = try await service.actionDetail(id: "act_1")

        try #require(fake.requests.count == 1)
        let request = fake.requests[0]
        #expect(request.operationID == "actionDetail")
        #expect(request.method == .get)
        #expect(request.path == "/actions/act_1")
        #expect(request.header("Authorization") == "Bearer access-detail-111")
        #expect(
            action
                == Action(
                    id: "act_1", content: "오늘 2분만 읽기", status: .done,
                    savedAt: Self.date("2026-10-24T03:00:00Z"), doneAt: Self.date("2026-11-05T03:00:00Z"),
                    sources: [
                        ActionSource(
                            highlightId: "hl_1", text: "작은 습관이 큰 차이를 만든다", page: 132,
                            bookTitle: "아주 작은 습관의 힘", deleted: false),
                        ActionSource(
                            highlightId: "hl_2", text: "환경이 행동을 만든다", page: nil,
                            bookTitle: "아주 작은 습관의 힘", deleted: false),
                        ActionSource(highlightId: nil, text: nil, page: 7, bookTitle: "데미안", deleted: true),
                    ]))
    }

    @Test("MY-07 V16 ActionsAPI.actionDetail 404 → APIError.server(status: 404) / 연결 실패 → APIError.network")
    func detailMapsErrors() async throws {
        let fake = FakeTransport(replies: [
            .json(404, Self.errorJSON(code: "NOT_FOUND", message: "해보기를 찾을 수 없어요")),
            .failure(URLError(.notConnectedToInternet)),
        ])
        let service = Self.service(fake)

        await #expect(throws: APIError.server(status: 404, code: "NOT_FOUND", message: "해보기를 찾을 수 없어요")) {
            _ = try await service.actionDetail(id: "act_9")
        }
        await #expect(throws: APIError.network(.notConnectedToInternet)) {
            _ = try await service.actionDetail(id: "act_9")
        }

        #expect(fake.requests.count == 2)
        #expect(fake.requests.allSatisfy { $0.method == .get && $0.path == "/actions/act_9" })
    }

    @Test(
        "MY-08 V17 /app-config의 actionContentMaxLength 140 → AppConfig.actionContentMaxLength 140 / update(content:) 본문 {content}만, status 키 없음"
    )
    func appConfigReadsActionContentMaxLengthAndUpdateSendsContentOnly() async throws {
        let configFake = FakeTransport(replies: [.json(200, Self.appConfigJSON)])
        let configService = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: configFake)

        let config = try await configService.appConfig()

        #expect(config.actionContentMaxLength == 140)
        #expect(config.highlightEditMaxLength == 2000)

        // update(content:)
        let fake = FakeTransport(replies: [
            .json(
                200,
                """
                {
                  "id": "act_1", "content": "새 문구", "status": "todo",
                  "savedAt": "2026-10-24T03:00:00Z", "doneAt": null, "sources": []
                }
                """
            )
        ])
        let service = Self.service(fake)

        let updated = try await service.update(id: "act_1", content: "새 문구", status: nil)

        try #require(fake.requests.count == 1)
        let request = fake.requests[0]
        #expect(request.method == .patch)
        #expect(request.path == "/actions/act_1")
        let data = try #require(request.body)
        let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(body["content"] as? String == "새 문구")
        #expect(body["status"] == nil)
        #expect(body.count == 1)
        #expect(updated.content == "새 문구")
    }
}
