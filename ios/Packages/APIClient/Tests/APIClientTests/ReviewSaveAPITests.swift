import APIClient
import Foundation
import Testing

@Suite
struct ReviewSaveAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-save-666", refreshToken: "refresh-save-666")

    private static func makeService(_ fake: ReviewFakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    private static func bodyObject(_ request: RecordedRequest) throws -> [String: Any] {
        let data = try #require(request.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// 본문 `selections`를 `[[start, end]]`로.
    private static func pairs(_ body: [String: Any]) throws -> [[Int]] {
        let selections = try #require(body["selections"] as? [[String: Any]])
        return try selections.map { item in
            let start = try #require((item["start"] as? NSNumber)?.intValue)
            let end = try #require((item["end"] as? NSNumber)?.intValue)
            return [start, end]
        }
    }

    private static func draftJSON(selections: String, manualTexts: String, skipped: Bool) -> String {
        """
        { "draft": { "selections": \(selections), "manualTexts": \(manualTexts), "skipped": \(skipped),
          "updatedAt": "2026-11-09T10:00:00Z" } }
        """
    }

    private static func completeJSON(next: String, savedCount: Int) -> String {
        """
        { "savedCount": \(savedCount), "sentenceCount": 4, "highlightIds": [], "next": "\(next)" }
        """
    }

    @Test(
        "REV-13 V55 saveDraft → PUT /sessions/se_1/review/photos/ph_1 본문 selections [{start,end}]·manualTexts·skipped false, pageNumber 키 없음. 200 → 끝"
    )
    func saveDraftSendsBodyWithoutPageNumber() async throws {
        let fake = ReviewFakeTransport(replies: [
            .json(
                200,
                Self.draftJSON(
                    selections: #"[{ "start": 3, "end": 4 }, { "start": 7, "end": 7 }]"#,
                    manualTexts: #"["직접 입력"]"#, skipped: false))
        ])
        let service = Self.makeService(fake)
        let draft = ReviewDraftRequest(
            selections: [ReviewRange(start: 3, end: 4), ReviewRange(start: 7, end: 7)],
            manualTexts: ["직접 입력"],
            skipped: false
        )

        try await service.saveDraft(sessionId: "se_1", photoId: "ph_1", draft: draft)

        #expect(fake.callCount == 1)
        let sent = try #require(fake.requests.first)
        #expect(sent.method == .put)
        #expect(sent.path == "/sessions/se_1/review/photos/ph_1")
        #expect(sent.header("Authorization") == "Bearer access-save-666")
        let body = try Self.bodyObject(sent)
        #expect(try Self.pairs(body) == [[3, 4], [7, 7]])
        #expect(body["manualTexts"] as? [String] == ["직접 입력"])
        #expect(body["skipped"] as? Bool == false)
        #expect(body.keys.contains("pageNumber") == false)
        #expect(Set(body.keys) == ["selections", "manualTexts", "skipped"])
    }

    @Test("REV-08 V56 saveDraft 건너뛰기 → 본문 skipped true, selections []")
    func saveDraftSendsSkipped() async throws {
        let fake = ReviewFakeTransport(replies: [
            .json(200, Self.draftJSON(selections: "[]", manualTexts: "[]", skipped: true))
        ])
        let service = Self.makeService(fake)

        try await service.saveDraft(
            sessionId: "se_1", photoId: "ph_2",
            draft: ReviewDraftRequest(selections: [], manualTexts: [], skipped: true))

        let sent = try #require(fake.requests.first)
        #expect(sent.method == .put)
        #expect(sent.path == "/sessions/se_1/review/photos/ph_2")
        let body = try Self.bodyObject(sent)
        #expect(body["skipped"] as? Bool == true)
        #expect(try Self.pairs(body) == [])
        #expect(body.keys.contains("pageNumber") == false)
    }

    @Test(
        "REV-13 V57 saveDraft 연결 실패 → APIError.network / 409 SESSION_CLOSED → APIError.server(409, SESSION_CLOSED)"
    )
    func saveDraftNetworkAndClosed() async throws {
        let fake = ReviewFakeTransport(replies: [
            .failure(URLError(.notConnectedToInternet)),
            .json(409, #"{ "code": "SESSION_CLOSED", "message": "이미 마친 독서예요" }"#),
        ])
        let service = Self.makeService(fake)
        let draft = ReviewDraftRequest(selections: [ReviewRange(start: 1, end: 1)], manualTexts: [], skipped: false)

        await #expect(throws: APIError.network(.notConnectedToInternet)) {
            try await service.saveDraft(sessionId: "se_1", photoId: "ph_1", draft: draft)
        }
        await #expect(throws: APIError.server(status: 409, code: "SESSION_CLOSED", message: "이미 마친 독서예요")) {
            try await service.saveDraft(sessionId: "se_1", photoId: "ph_1", draft: draft)
        }
        #expect(fake.callCount == 2)
    }

    @Test(
        "REV-13 V75 saveDraft 409 REVIEW_NOT_READY / 409 INVALID_STATE / 422 → APIError.server 그 코드. 대조군: 200 → 던지지 않음"
    )
    func saveDraftRejections() async throws {
        let fake = ReviewFakeTransport(replies: [
            .json(409, #"{ "code": "REVIEW_NOT_READY", "message": "아직 소화 중이에요" }"#),
            .json(409, #"{ "code": "INVALID_STATE", "message": "다시 불러와 주세요" }"#),
            .json(422, #"{ "code": "INVALID_SELECTION", "message": "고른 문장을 확인해 주세요" }"#),
            .json(200, Self.draftJSON(selections: #"[{ "start": 1, "end": 1 }]"#, manualTexts: "[]", skipped: false)),
        ])
        let service = Self.makeService(fake)
        let draft = ReviewDraftRequest(selections: [ReviewRange(start: 1, end: 1)], manualTexts: [], skipped: false)

        await #expect(throws: APIError.server(status: 409, code: "REVIEW_NOT_READY", message: "아직 소화 중이에요")) {
            try await service.saveDraft(sessionId: "se_1", photoId: "ph_1", draft: draft)
        }
        await #expect(throws: APIError.server(status: 409, code: "INVALID_STATE", message: "다시 불러와 주세요")) {
            try await service.saveDraft(sessionId: "se_1", photoId: "ph_1", draft: draft)
        }
        await #expect(
            throws: APIError.server(status: 422, code: "INVALID_SELECTION", message: "고른 문장을 확인해 주세요")
        ) {
            try await service.saveDraft(sessionId: "se_1", photoId: "ph_1", draft: draft)
        }
        // 대조군: 200
        try await service.saveDraft(sessionId: "se_1", photoId: "ph_1", draft: draft)
        #expect(fake.callCount == 4)
    }

    @Test(
        "REV-12 V58 completeReview → POST /sessions/se_1/review/complete, 헤더 Idempotency-Key. 200 next action → .action / next summary → .summary"
    )
    func completeSendsKeyAndReadsNext() async throws {
        let fake = ReviewFakeTransport(replies: [
            .json(200, Self.completeJSON(next: "action", savedCount: 3)),
            .json(200, Self.completeJSON(next: "summary", savedCount: 0)),
        ])
        let service = Self.makeService(fake)
        let key = "6F9619FF-8B86-D011-B42D-00C04FC964FF"

        let first = try await service.completeReview(sessionId: "se_1", idempotencyKey: key)
        let second = try await service.completeReview(sessionId: "se_1", idempotencyKey: key)

        #expect(first == .action)
        #expect(second == .summary)
        #expect(fake.callCount == 2)
        let sent = try #require(fake.requests.first)
        #expect(sent.method == .post)
        #expect(sent.path == "/sessions/se_1/review/complete")
        #expect(sent.header("Idempotency-Key") == key)
        #expect(sent.header("Authorization") == "Bearer access-save-666")
        #expect(fake.requests[1].header("Idempotency-Key") == key)
    }

    @Test(
        "REV-12 V61 completeReview 409 IDEMPOTENCY_IN_PROGRESS / 409 REVIEW_NOT_READY → APIError.server 그 코드. V59 연결 실패 → APIError.network"
    )
    func completeErrors() async throws {
        let fake = ReviewFakeTransport(replies: [
            .json(409, #"{ "code": "IDEMPOTENCY_IN_PROGRESS", "message": "잠시 뒤에 다시 해 주세요" }"#),
            .json(409, #"{ "code": "REVIEW_NOT_READY", "message": "아직 소화 중이에요" }"#),
            .failure(URLError(.notConnectedToInternet)),
        ])
        let service = Self.makeService(fake)
        let key = "7A1B2C3D-4E5F-4061-8273-94A5B6C7D8E9"

        await #expect(
            throws: APIError.server(status: 409, code: "IDEMPOTENCY_IN_PROGRESS", message: "잠시 뒤에 다시 해 주세요")
        ) {
            _ = try await service.completeReview(sessionId: "se_1", idempotencyKey: key)
        }
        await #expect(throws: APIError.server(status: 409, code: "REVIEW_NOT_READY", message: "아직 소화 중이에요")) {
            _ = try await service.completeReview(sessionId: "se_1", idempotencyKey: key)
        }
        await #expect(throws: APIError.network(.notConnectedToInternet)) {
            _ = try await service.completeReview(sessionId: "se_1", idempotencyKey: key)
        }
        #expect(fake.requests.map { $0.header("Idempotency-Key") } == [key, key, key])
    }

    @Test("REV-12 V65 ReviewDraftRequest의 String(describing:) → 직접 입력 글을 담지 않는다")
    func draftRequestDescriptionHidesManualText() {
        let draft = ReviewDraftRequest(
            selections: [ReviewRange(start: 3, end: 4)], manualTexts: ["직접 입력 비밀 글"], skipped: false)

        #expect(!String(describing: draft).contains("직접 입력 비밀 글"))
    }
}
