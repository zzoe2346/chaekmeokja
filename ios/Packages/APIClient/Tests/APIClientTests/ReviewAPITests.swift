import APIClient
import Foundation
import Testing

@Suite
struct ReviewAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-review-555", refreshToken: "refresh-review-555")
    private static let etag = #""e1""#

    private static func makeService(_ fake: ReviewFakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    private static func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    private static func photoJSON(
        _ photoId: String, shotOrder: Int, status: String, marked: String = "[]", recommended: String = "[]",
        draft: String = "null", sentenceCount: Int = 0
    ) -> String {
        """
        { "photoId": "\(photoId)", "shotOrder": \(shotOrder), "status": "\(status)", "pageNumber": null,
          "sentenceCount": \(sentenceCount), "otherSentenceCount": 0,
          "marked": \(marked), "recommended": \(recommended), "draft": \(draft) }
        """
    }

    private static func reviewJSON(photos: [String], ready: Int, total: Int, pollAfterMs: Int?) -> String {
        """
        { "sessionId": "se_1", "status": "reviewing", "photos": [\(photos.joined(separator: ", "))],
          "progress": { "ready": \(ready), "total": \(total) },
          "pollAfterMs": \(pollAfterMs.map(String.init) ?? "null") }
        """
    }

    /// `.fresh`의 응답과 ETag. `.notModified`면 던진다.
    private static func fresh(_ fetch: ReviewFetch) throws -> (review: SessionReview, etag: String?) {
        guard case .fresh(let review, let etag) = fetch else {
            throw CocoaError(.coderReadCorrupt)
        }
        return (review, etag)
    }

    private static func review(_ fetch: ReviewFetch) throws -> SessionReview {
        try fresh(fetch).review
    }

    @Test(
        "REV-01 V47 review(ifNoneMatch nil) → GET /sessions/se_1/review, If-None-Match 없음, 응답 ETag \"e1\" → .fresh(etag \"e1\"). ifNoneMatch \"e1\" → If-None-Match \"e1\", 304 → .notModified"
    )
    func reviewSendsIfNoneMatchAndReadsETag() async throws {
        let body = Self.reviewJSON(
            photos: [Self.photoJSON("ph_1", shotOrder: 1, status: "processing")], ready: 0, total: 1,
            pollAfterMs: 2000)
        let fake = ReviewFakeTransport(replies: [
            .json(200, body, headers: ["ETag": Self.etag]),
            .empty(304, headers: ["ETag": Self.etag]),
        ])
        let service = Self.makeService(fake)

        let first = try await service.review(sessionId: "se_1", ifNoneMatch: nil)

        let firstRequest = try #require(fake.requests.first)
        #expect(firstRequest.method == .get)
        #expect(firstRequest.path == "/sessions/se_1/review")
        #expect(firstRequest.header("Authorization") == "Bearer access-review-555")
        #expect(firstRequest.header("If-None-Match") == nil)
        let (review, etag) = try Self.fresh(first)
        #expect(etag == #""e1""#)
        #expect(review.sessionId == "se_1")
        #expect(review.pollAfterMs == 2000)

        // 받은 ETag로 다시 → 304
        let second = try await service.review(sessionId: "se_1", ifNoneMatch: Self.etag)

        #expect(fake.callCount == 2)
        let secondRequest = try #require(fake.requests.last)
        #expect(secondRequest.path == "/sessions/se_1/review")
        #expect(secondRequest.header("If-None-Match") == #""e1""#)
        #expect(second == .notModified)
    }

    @Test(
        "REV-01 V45 사진 4장(ready, low_ocr, processing, registered) 응답 → 상태 넷, progress, pollAfterMs 2000. 대조군: pollAfterMs null → nil"
    )
    func reviewDecodesPhotoStatuses() async throws {
        let photos = [
            Self.photoJSON("ph_1", shotOrder: 1, status: "ready"),
            Self.photoJSON("ph_2", shotOrder: 2, status: "low_ocr"),
            Self.photoJSON("ph_3", shotOrder: 3, status: "processing"),
            Self.photoJSON("ph_4", shotOrder: 4, status: "registered"),
        ]
        let fake = ReviewFakeTransport(replies: [
            .json(200, Self.reviewJSON(photos: photos, ready: 2, total: 4, pollAfterMs: 2000)),
            .json(200, Self.reviewJSON(photos: photos, ready: 2, total: 4, pollAfterMs: nil)),
        ])
        let service = Self.makeService(fake)

        let review = try Self.review(try await service.review(sessionId: "se_1", ifNoneMatch: nil))

        #expect(review.sessionId == "se_1")
        #expect(review.status == "reviewing")
        #expect(review.photos.map(\.photoId) == ["ph_1", "ph_2", "ph_3", "ph_4"])
        #expect(review.photos.map(\.shotOrder) == [1, 2, 3, 4])
        #expect(review.photos.map(\.status) == [.ready, .lowOcr, .processing, .registered])
        #expect(review.photos.map(\.pageNumber) == [nil, nil, nil, nil])
        #expect(review.photos.map(\.draft) == [nil, nil, nil, nil])
        #expect(review.progress == ReviewProgress(ready: 2, total: 4))
        #expect(review.pollAfterMs == 2000)

        // 대조군: pollAfterMs null
        let noPoll = try Self.review(try await service.review(sessionId: "se_1", ifNoneMatch: nil))

        #expect(noPoll.pollAfterMs == nil)
    }

    @Test(
        "REV-02 V49 draft null, marked [3,4]·[7,7], recommended [5,5] → 그대로 읽음. 대조군: draft.selections [[5,5]] → ReviewDraft(selections [5,5])"
    )
    func reviewDecodesMarkedRecommendedAndDraft() async throws {
        let marked = """
            [ { "start": 3, "end": 4, "text": "첫 표시", "markType": "highlighter" },
              { "start": 7, "end": 7, "text": "둘째 표시", "markType": "underline" } ]
            """
        let recommended = #"[ { "start": 5, "end": 5, "text": "추천" } ]"#
        let draft = """
            { "selections": [ { "start": 5, "end": 5 } ], "manualTexts": [], "skipped": false,
              "updatedAt": "2026-11-09T10:05:00Z" }
            """
        let photos = [
            Self.photoJSON(
                "ph_1", shotOrder: 1, status: "ready", marked: marked, recommended: recommended, sentenceCount: 9),
            Self.photoJSON(
                "ph_2", shotOrder: 2, status: "ready", marked: marked, recommended: recommended, draft: draft,
                sentenceCount: 9),
        ]
        let fake = ReviewFakeTransport(replies: [
            .json(200, Self.reviewJSON(photos: photos, ready: 2, total: 2, pollAfterMs: nil))
        ])
        let service = Self.makeService(fake)

        let review = try Self.review(try await service.review(sessionId: "se_1", ifNoneMatch: nil))

        let first = try #require(review.photos.first)
        #expect(first.draft == nil)
        #expect(first.sentenceCount == 9)
        #expect(
            first.marked == [
                ReviewMarked(start: 3, end: 4, text: "첫 표시", markType: "highlighter"),
                ReviewMarked(start: 7, end: 7, text: "둘째 표시", markType: "underline"),
            ])
        #expect(first.recommended == [ReviewRecommended(start: 5, end: 5, text: "추천")])

        // 대조군: draft 있음
        let second = try #require(review.photos.last)
        #expect(
            second.draft
                == ReviewDraft(
                    selections: [ReviewRange(start: 5, end: 5)],
                    manualTexts: [],
                    skipped: false,
                    updatedAt: Self.date("2026-11-09T10:05:00Z")
                ))
    }

    @Test("REV-01 V48 연결 실패 → APIError.network / 500 → APIError.server(500)")
    func reviewErrors() async throws {
        let fake = ReviewFakeTransport(replies: [
            .failure(URLError(.notConnectedToInternet)),
            .json(500, #"{ "code": "INTERNAL_ERROR", "message": "잠시 뒤에 다시 해 주세요" }"#),
        ])
        let service = Self.makeService(fake)

        await #expect(throws: APIError.network(.notConnectedToInternet)) {
            _ = try await service.review(sessionId: "se_1", ifNoneMatch: nil)
        }
        await #expect(throws: APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")) {
            _ = try await service.review(sessionId: "se_1", ifNoneMatch: nil)
        }
        #expect(fake.callCount == 2)
    }
}
