import APIClient
import Foundation
import Testing

/// AI 추천을 버튼으로 받기: 사진의 `recommendation`을 읽고, 받기 요청을 보낸다.
@Suite
struct ReviewLateRecommendAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-late-777", refreshToken: "refresh-late-777")

    private static func makeService(_ fake: ReviewFakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    private static func photoJSON(_ photoId: String, recommendation: String?) -> String {
        let field = recommendation.map { #", "recommendation": "\#($0)""# } ?? ""
        return """
            { "photoId": "\(photoId)", "shotOrder": 1, "status": "ready", "pageNumber": null,
              "sentenceCount": 3, "otherSentenceCount": 3, "marked": [], "recommended": [], "draft": null\(field) }
            """
    }

    @Test(
        "LATE-REC recommendation none·pending·done·unavailable·모르는 값·없음 → none, pending, done, unavailable, unknown, done(이 칸이 없던 서버)"
    )
    func readsRecommendation() async throws {
        let values: [String?] = ["none", "pending", "done", "unavailable", "later", nil]
        let photos = values.enumerated().map { Self.photoJSON("ph_\($0.offset)", recommendation: $0.element) }
        let body = """
            { "sessionId": "se_1", "status": "reviewing", "photos": [\(photos.joined(separator: ", "))],
              "progress": { "ready": 6, "total": 6 }, "pollAfterMs": 2000 }
            """
        let fake = ReviewFakeTransport(replies: [.json(200, body)])

        let fetch = try await Self.makeService(fake).review(sessionId: "se_1", ifNoneMatch: nil)

        // 304가 아니라 본문이 와야 한다
        guard case .fresh(let review, _) = fetch else { throw CocoaError(.coderReadCorrupt) }
        #expect(review.photos.map(\.recommendation) == [.none, .pending, .done, .unavailable, .unknown, .done])
        #expect(review.pollAfterMs == 2000)
    }

    @Test(
        "LATE-REC requestRecommendation → POST /sessions/se_1/review/photos/ph_1/recommendation. 200 pending → .pending / 200 done → .done / 409 INVALID_STATE → APIError.server"
    )
    func requestsRecommendation() async throws {
        let fake = ReviewFakeTransport(replies: [
            .json(200, #"{ "recommendation": "pending" }"#),
            .json(200, #"{ "recommendation": "done" }"#),
            .json(409, #"{ "code": "INVALID_STATE", "message": "지금은 할 수 없어요" }"#),
        ])
        let service = Self.makeService(fake)

        let first = try await service.requestRecommendation(sessionId: "se_1", photoId: "ph_1")
        let second = try await service.requestRecommendation(sessionId: "se_1", photoId: "ph_1")

        #expect(first == .pending)
        #expect(second == .done)
        await #expect(throws: APIError.server(status: 409, code: "INVALID_STATE", message: "지금은 할 수 없어요")) {
            _ = try await service.requestRecommendation(sessionId: "se_1", photoId: "ph_1")
        }
        let sent = try #require(fake.requests.first)
        #expect(sent.method == .post)
        #expect(sent.path == "/sessions/se_1/review/photos/ph_1/recommendation")
        #expect(sent.header("Authorization") == "Bearer access-late-777")
    }
}
