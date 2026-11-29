import APIClient
import Foundation
import Testing

/// 문장 감상 읽기·저장(SEO-207). 서버 계약은 SEO-206의 `PUT /highlights/{id}/feeling`과 상세의 `feeling`.
@Suite
struct HighlightFeelingAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-feeling-111", refreshToken: "refresh-feeling-111")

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

    /// `feeling` 칸에 `feeling`(JSON 글)을 넣은 상세.
    private static func detailJSON(id: String = "hl_1", feeling: String) -> String {
        """
        {
          "id": "\(id)", "text": "작은 습관이 큰 차이를 만든다", "originalText": null,
          "editMethod": null, "page": 132, "savedAt": "2026-10-24T03:00:00Z",
          "book": { "id": "bk_1", "title": "아주 작은 습관의 힘" }, "photoId": "ph_1",
          "markType": "underline", "sentenceCount": 1, "actions": [],
          "feeling": \(feeling)
        }
        """
    }

    @Test(
        "SEO-207 V5 FeelingEmotion.allCases → comfort, insight, empathy, excitement, awe, reflection, question, resolve 8개, rawValue가 서버 키"
    )
    func emotionKeys() {
        #expect(
            FeelingEmotion.allCases == [
                .comfort, .insight, .empathy, .excitement, .awe, .reflection, .question, .resolve,
            ])
        #expect(
            FeelingEmotion.allCases.map(\.rawValue) == [
                "comfort", "insight", "empathy", "excitement", "awe", "reflection", "question", "resolve",
            ])
    }

    @Test(
        "SEO-207 V6 saveFeeling(4, [comfort, resolve], 메모) → PUT /highlights/hl_1/feeling 본문 세 칸, 응답 feeling이 HighlightDetail.feeling. 대조군: 세 칸 빔 → rating null(또는 빠짐), 응답 feeling null → nil"
    )
    func saveFeelingSendsAllThreeFields() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                Self.detailJSON(
                    feeling: """
                        { "rating": 4, "emotions": ["comfort", "resolve"], "memo": "다시 읽고 싶다",
                          "updatedAt": "2026-11-20T01:00:00Z" }
                        """)),
            .json(200, Self.detailJSON(feeling: "null")),
        ])
        let service = Self.service(fake)

        let saved = try await service.saveFeeling(
            id: "hl_1", rating: 4, emotions: [.comfort, .resolve], memo: "다시 읽고 싶다")

        try #require(fake.requests.count == 1)
        let request = fake.requests[0]
        #expect(request.method == .put)
        #expect(request.path == "/highlights/hl_1/feeling")
        #expect(request.header("Authorization") == "Bearer access-feeling-111")
        let body = try Self.jsonBody(request)
        #expect(Set(body.keys) == ["rating", "emotions", "memo"])
        #expect(body["rating"] as? Int == 4)
        #expect(body["emotions"] as? [String] == ["comfort", "resolve"])
        #expect(body["memo"] as? String == "다시 읽고 싶다")
        #expect(
            saved.feeling
                == HighlightFeeling(
                    rating: 4, emotions: [.comfort, .resolve], memo: "다시 읽고 싶다",
                    updatedAt: Self.date("2026-11-20T01:00:00Z")))
        #expect(saved.id == "hl_1")
        #expect(saved.text == "작은 습관이 큰 차이를 만든다")

        // 대조군: 세 칸이 모두 빈 저장 → 서버가 감상을 지우고 feeling null.
        let cleared = try await service.saveFeeling(id: "hl_1", rating: nil, emotions: [], memo: "")

        try #require(fake.requests.count == 2)
        let clearBody = try Self.jsonBody(fake.requests[1])
        #expect(fake.requests[1].method == .put)
        #expect(fake.requests[1].path == "/highlights/hl_1/feeling")
        #expect(!clearBody.keys.contains("rating") || clearBody["rating"] is NSNull)
        #expect(clearBody["emotions"] as? [String] == [])
        #expect(clearBody["memo"] as? String == "")
        #expect(cleared.feeling == nil)
    }

    @Test(
        "SEO-207 V7 detail 응답 feeling { rating null, emotions [awe, longing, insight] } → rating nil, emotions [awe, insight](모르는 키 버림, 오류 아님), memo·updatedAt. 대조군: feeling null → nil, rating 5 → 5"
    )
    func detailReadsFeeling() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                Self.detailJSON(
                    feeling: """
                        { "rating": null, "emotions": ["awe", "longing", "insight"], "memo": "",
                          "updatedAt": "2026-11-21T02:00:00Z" }
                        """)),
            .json(200, Self.detailJSON(id: "hl_2", feeling: "null")),
            .json(
                200,
                Self.detailJSON(
                    id: "hl_3",
                    feeling: """
                        { "rating": 5, "emotions": [], "memo": "평생 가져갈 문장", "updatedAt": "2026-11-21T03:00:00Z" }
                        """)),
        ])
        let service = Self.service(fake)

        let detail = try await service.detail(id: "hl_1")

        #expect(
            detail.feeling
                == HighlightFeeling(
                    rating: nil, emotions: [.awe, .insight], memo: "",
                    updatedAt: Self.date("2026-11-21T02:00:00Z")))

        let none = try await service.detail(id: "hl_2")
        #expect(none.feeling == nil)
        #expect(none.id == "hl_2")

        let rated = try await service.detail(id: "hl_3")
        #expect(rated.feeling?.rating == 5)
        #expect(rated.feeling?.emotions == [])
        #expect(rated.feeling?.memo == "평생 가져갈 문장")
        #expect(fake.requests.map(\.path) == ["/highlights/hl_1", "/highlights/hl_2", "/highlights/hl_3"])
    }

    @Test(
        "SEO-207 V8 saveFeeling의 서버 에러 → APIError.server에 422 VALIDATION_FAILED, 남의 문장 404 NOT_FOUND. 대조군: 200 → 던지지 않음"
    )
    func saveFeelingErrors() async throws {
        let fake = FakeTransport(replies: [
            .json(422, Self.errorJSON(code: "VALIDATION_FAILED", message: "입력한 내용을 확인해 주세요")),
            .json(404, Self.errorJSON(code: "NOT_FOUND", message: "문장을 찾을 수 없어요")),
            .json(200, Self.detailJSON(feeling: "null")),
        ])
        let service = Self.service(fake)

        await #expect(
            throws: APIError.server(status: 422, code: "VALIDATION_FAILED", message: "입력한 내용을 확인해 주세요")
        ) {
            _ = try await service.saveFeeling(id: "hl_1", rating: 9, emotions: [], memo: "")
        }
        await #expect(throws: APIError.server(status: 404, code: "NOT_FOUND", message: "문장을 찾을 수 없어요")) {
            _ = try await service.saveFeeling(id: "hl_other", rating: 3, emotions: [], memo: "")
        }
        let saved = try await service.saveFeeling(id: "hl_1", rating: nil, emotions: [], memo: "")
        #expect(saved.feeling == nil)
        #expect(fake.requests.count == 3)
        #expect(fake.requests[1].path == "/highlights/hl_other/feeling")
    }
}
