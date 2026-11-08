import APIClient
import Foundation
import Testing

@Suite
struct HighlightDetailAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-detail-111", refreshToken: "refresh-detail-111")

    private static func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    private static func service(_ fake: FakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    /// 요청 본문을 JSON 객체로 읽는다.
    private static func jsonBody(_ request: RecordedRequest) throws -> [String: Any] {
        let data = try #require(request.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private static func errorJSON(code: String, message: String) -> String {
        """
        { "code": "\(code)", "message": "\(message)", "details": null }
        """
    }

    private static let detailJSON = """
        {
          "id": "hl_1", "text": "작은 습관이 큰 차이를 만든다", "originalText": "작은 습관이 큰 차이를 만듬다",
          "editMethod": "manual", "page": 132, "savedAt": "2026-10-24T03:00:00Z",
          "book": { "id": "bk_1", "title": "아주 작은 습관의 힘" }, "photoId": "ph_1",
          "markType": "underline", "sentenceCount": 1,
          "actions": [
            { "id": "act_1", "content": "오늘 2분만 읽기", "status": "todo" },
            { "id": "act_2", "content": "책상 위를 비우기", "status": "done" }
          ]
        }
        """

    private static let nullDetailJSON = """
        {
          "id": "hl_2", "text": "새 글", "originalText": null, "editMethod": null,
          "page": null, "savedAt": "2026-10-24T03:00:00Z", "book": null, "photoId": null,
          "markType": "underline", "sentenceCount": 1, "actions": []
        }
        """

    private static let expectedDetail = HighlightDetail(
        id: "hl_1",
        text: "작은 습관이 큰 차이를 만든다",
        page: 132,
        savedAt: date("2026-10-24T03:00:00Z"),
        book: HighlightBookLabel(id: "bk_1", title: "아주 작은 습관의 힘"),
        photoId: "ph_1",
        actions: [
            HighlightAction(id: "act_1", content: "오늘 2분만 읽기", status: "todo"),
            HighlightAction(id: "act_2", content: "책상 위를 비우기", status: "done"),
        ]
    )

    @Test(
        "MY-03 V57 detail → GET /highlights/{id}, 응답이 HighlightDetail로(actions, book·page·photoId null 포함) / similar → GET /highlights/{id}/similar, items가 SimilarHighlight로"
    )
    func detailAndSimilar() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.detailJSON),
            .json(200, Self.nullDetailJSON),
            .json(
                200,
                """
                {
                  "items": [
                    { "id": "hl_21", "text": "같은 책 문장", "bookId": "bk_1", "bookTitle": "아주 작은 습관의 힘",
                      "page": 171, "score": 0.91 },
                    { "id": "hl_22", "text": "책 없는 문장", "bookId": null, "bookTitle": null,
                      "page": null, "score": 0.73 }
                  ]
                }
                """
            ),
        ])
        let service = Self.service(fake)

        let detail = try await service.detail(id: "hl_1")

        try #require(fake.requests.count == 1)
        #expect(fake.requests[0].method == .get)
        #expect(fake.requests[0].path == "/highlights/hl_1")
        #expect(fake.requests[0].header("Authorization") == "Bearer access-detail-111")
        #expect(detail == Self.expectedDetail)
        #expect(detail.actions.map(\.isDone) == [false, true])

        let nullDetail = try await service.detail(id: "hl_2")

        try #require(fake.requests.count == 2)
        #expect(fake.requests[1].path == "/highlights/hl_2")
        #expect(
            nullDetail
                == HighlightDetail(
                    id: "hl_2", text: "새 글", page: nil, savedAt: Self.date("2026-10-24T03:00:00Z"),
                    book: nil, photoId: nil, actions: []))

        let similar = try await service.similar(id: "hl_1")

        try #require(fake.requests.count == 3)
        #expect(fake.requests[2].method == .get)
        #expect(fake.requests[2].path == "/highlights/hl_1/similar")
        #expect(
            similar == [
                SimilarHighlight(
                    id: "hl_21", text: "같은 책 문장", bookId: "bk_1", bookTitle: "아주 작은 습관의 힘", page: 171),
                SimilarHighlight(id: "hl_22", text: "책 없는 문장", bookId: nil, bookTitle: nil, page: nil),
            ])
    }

    @Test(
        "MY-03 V57 edit → PATCH /highlights/{id} 본문 { editedText, editMethod } / aiCorrection → POST /highlights/{id}/ai-correction / delete → DELETE /highlights/{id} 204"
    )
    func editAICorrectionAndDelete() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.detailJSON),
            .json(200, Self.detailJSON),
            .json(
                200,
                """
                { "changed": true, "suggestedText": "생각을 다시 시작하게", "promptVersion": "v1" }
                """
            ),
            .empty(204),
        ])
        let service = Self.service(fake)

        let edited = try await service.edit(id: "hl_1", text: "작은 습관이 큰 차이를 만든다", method: .manual)

        try #require(fake.requests.count == 1)
        let manual = fake.requests[0]
        #expect(manual.method == .patch)
        #expect(manual.path == "/highlights/hl_1")
        #expect(manual.header("Authorization") == "Bearer access-detail-111")
        let manualBody = try Self.jsonBody(manual)
        #expect(Set(manualBody.keys) == ["editedText", "editMethod"])
        #expect(manualBody["editedText"] as? String == "작은 습관이 큰 차이를 만든다")
        #expect(manualBody["editMethod"] as? String == "manual")
        #expect(edited == Self.expectedDetail)

        _ = try await service.edit(id: "hl_1", text: "생각을 다시 시작하게", method: .ai)

        try #require(fake.requests.count == 2)
        let aiBody = try Self.jsonBody(fake.requests[1])
        #expect(aiBody["editedText"] as? String == "생각을 다시 시작하게")
        #expect(aiBody["editMethod"] as? String == "ai")

        let correction = try await service.aiCorrection(id: "hl_1")

        try #require(fake.requests.count == 3)
        #expect(fake.requests[2].method == .post)
        #expect(fake.requests[2].path == "/highlights/hl_1/ai-correction")
        #expect(correction == AICorrection(changed: true, suggestedText: "생각을 다시 시작하게"))

        try await service.delete(id: "hl_1")

        try #require(fake.requests.count == 4)
        #expect(fake.requests[3].method == .delete)
        #expect(fake.requests[3].path == "/highlights/hl_1")
        #expect(fake.requests[3].header("Authorization") == "Bearer access-detail-111")
    }

    @Test(
        "MY-03 V57 PhotosAPI.imageURL → GET /photos/{photoId}/image, url·expiresAt / changePageNumber(200) → PATCH /photos/{photoId} 본문 pageNumber 200 / changePageNumber(nil) 본문에 \"pageNumber\": null(키가 빠지지 않음)"
    )
    func photos() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                """
                { "url": "https://storage.example.test/photos/ph_1.jpg?sig=abc", "expiresAt": "2026-11-08T01:10:00Z" }
                """
            ),
            .json(
                200,
                """
                { "photoId": "ph_1", "sessionId": "ses_1", "shotOrder": 1, "status": "uploaded", "pageNumber": 200 }
                """
            ),
            .json(
                200,
                """
                { "photoId": "ph_1", "sessionId": "ses_1", "shotOrder": 1, "status": "uploaded", "pageNumber": null }
                """
            ),
        ])
        let service = Self.service(fake)

        let image = try await service.imageURL(photoId: "ph_1")

        try #require(fake.requests.count == 1)
        #expect(fake.requests[0].method == .get)
        #expect(fake.requests[0].path == "/photos/ph_1/image")
        #expect(fake.requests[0].header("Authorization") == "Bearer access-detail-111")
        #expect(
            image
                == PhotoImageURL(
                    url: URL(string: "https://storage.example.test/photos/ph_1.jpg?sig=abc")!,
                    expiresAt: Self.date("2026-11-08T01:10:00Z")))

        let changed = try await service.changePageNumber(photoId: "ph_1", page: 200)

        try #require(fake.requests.count == 2)
        let setRequest = fake.requests[1]
        #expect(setRequest.method == .patch)
        #expect(setRequest.path == "/photos/ph_1")
        let setBody = try Self.jsonBody(setRequest)
        #expect(Set(setBody.keys) == ["pageNumber"])
        #expect(setBody["pageNumber"] as? Int == 200)
        #expect(changed == 200)

        let cleared = try await service.changePageNumber(photoId: "ph_1", page: nil)

        try #require(fake.requests.count == 3)
        let clearRequest = fake.requests[2]
        #expect(clearRequest.method == .patch)
        #expect(clearRequest.path == "/photos/ph_1")
        let clearBody = try Self.jsonBody(clearRequest)
        #expect(clearBody.keys.contains("pageNumber"))
        #expect(clearBody["pageNumber"] is NSNull)
        #expect(cleared == nil)
    }

    @Test(
        "MY-03 V57 DevicesAPI.register → PUT /me/devices/{deviceId} 본문 { platform: \"ios\", pushToken, appVersion }, 204"
    )
    func registerDevice() async throws {
        let fake = FakeTransport(replies: [.empty(204)])
        let service = Self.service(fake)

        try await service.register(deviceId: "dev_1", pushToken: "ab01", appVersion: "1.2.0")

        try #require(fake.requests.count == 1)
        let request = fake.requests[0]
        #expect(request.method == .put)
        #expect(request.path == "/me/devices/dev_1")
        #expect(request.header("Authorization") == "Bearer access-detail-111")
        let body = try Self.jsonBody(request)
        #expect(Set(body.keys) == ["platform", "pushToken", "appVersion"])
        #expect(body["platform"] as? String == "ios")
        #expect(body["pushToken"] as? String == "ab01")
        #expect(body["appVersion"] as? String == "1.2.0")
    }

    @Test(
        "MY-05 V58 edit·aiCorrection의 서버 에러 응답 → APIError.server(status:code:message:)에 422 VALIDATION_FAILED, 429 RATE_LIMITED, 503 AI_CORRECTION_UNAVAILABLE"
    )
    func editAndAICorrectionErrors() async throws {
        let fake = FakeTransport(replies: [
            .json(422, Self.errorJSON(code: "VALIDATION_FAILED", message: "2000자까지 쓸 수 있어요")),
            .json(429, Self.errorJSON(code: "RATE_LIMITED", message: "오늘은 다 썼어요")),
            .json(503, Self.errorJSON(code: "AI_CORRECTION_UNAVAILABLE", message: "잠시 뒤에 다시 해 주세요")),
        ])
        let service = Self.service(fake)

        await #expect(
            throws: APIError.server(status: 422, code: "VALIDATION_FAILED", message: "2000자까지 쓸 수 있어요")
        ) {
            _ = try await service.edit(id: "hl_1", text: "너무 긴 글", method: .manual)
        }
        await #expect(throws: APIError.server(status: 429, code: "RATE_LIMITED", message: "오늘은 다 썼어요")) {
            _ = try await service.aiCorrection(id: "hl_1")
        }
        await #expect(
            throws: APIError.server(
                status: 503, code: "AI_CORRECTION_UNAVAILABLE", message: "잠시 뒤에 다시 해 주세요")
        ) {
            _ = try await service.aiCorrection(id: "hl_1")
        }
        #expect(fake.requests.count == 3)
    }
}
