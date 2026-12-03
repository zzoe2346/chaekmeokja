import APIClient
import Foundation
import Synchronization
import Testing

/// 마치기 응답에서 갈 곳과 확정한 문장 ID를 함께 읽는 `finishReview`(SEO-275).
@Suite
struct ReviewFinishAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-finish-275", refreshToken: "refresh-finish-275")

    private static func makeService(_ fake: ReviewFakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    private static func completeJSON(next: String, highlightIds: String, savedCount: Int) -> String {
        """
        { "savedCount": \(savedCount), "sentenceCount": 4, "highlightIds": \(highlightIds), "next": "\(next)" }
        """
    }

    /// `completeReview`만 구현한 가짜. `finishReview`는 프로토콜 기본 구현을 쓴다.
    private final class CompleteOnlyAPI: ReviewSaveAPI, Sendable {
        private let calls = Mutex<[String]>([])
        private let next: ReviewNext

        init(next: ReviewNext) {
            self.next = next
        }

        var completeCalls: [String] {
            calls.withLock { $0 }
        }

        func saveDraft(sessionId: String, photoId: String, draft: ReviewDraftRequest) async throws {}

        func completeReview(sessionId: String, idempotencyKey: String) async throws -> ReviewNext {
            calls.withLock { $0.append("\(sessionId) \(idempotencyKey)") }
            return next
        }
    }

    @Test(
        "SEO-275 V3 finishReview → POST /sessions/se_1/review/complete, 헤더 Idempotency-Key. 200 highlightIds [hl_2, hl_3]·next action → ReviewCompletion(action, [hl_2, hl_3]) / highlightIds []·next summary → (summary, []). 409 → APIError.server"
    )
    func finishReadsHighlightIdsAndNext() async throws {
        let fake = ReviewFakeTransport(replies: [
            .json(200, Self.completeJSON(next: "action", highlightIds: #"["hl_2", "hl_3"]"#, savedCount: 2)),
            .json(200, Self.completeJSON(next: "summary", highlightIds: "[]", savedCount: 0)),
            .json(409, #"{ "code": "IDEMPOTENCY_IN_PROGRESS", "message": "잠시 뒤에 다시 해 주세요" }"#),
        ])
        let service = Self.makeService(fake)
        let key = "3C2B1A09-8F7E-4D6C-9B5A-4E3D2C1B0A99"

        let first = try await service.finishReview(sessionId: "se_1", idempotencyKey: key)
        let second = try await service.finishReview(sessionId: "se_1", idempotencyKey: key)

        #expect(first == ReviewCompletion(next: .action, highlightIds: ["hl_2", "hl_3"]))
        #expect(second == ReviewCompletion(next: .summary, highlightIds: []))
        await #expect(
            throws: APIError.server(status: 409, code: "IDEMPOTENCY_IN_PROGRESS", message: "잠시 뒤에 다시 해 주세요")
        ) {
            _ = try await service.finishReview(sessionId: "se_1", idempotencyKey: key)
        }

        #expect(fake.callCount == 3)
        let sent = try #require(fake.requests.first)
        #expect(sent.method == .post)
        #expect(sent.path == "/sessions/se_1/review/complete")
        #expect(sent.header("Authorization") == "Bearer access-finish-275")
        #expect(fake.requests.map { $0.header("Idempotency-Key") } == [key, key, key])
    }

    @Test(
        "SEO-275 V4 finishReview를 따로 구현하지 않은 ReviewSaveAPI → completeReview를 같은 세션·키로 1번 부르고 (그 next, highlightIds [])"
    )
    func defaultFinishFallsBackToComplete() async throws {
        let api = CompleteOnlyAPI(next: .summary)

        let completion = try await api.finishReview(sessionId: "se_7", idempotencyKey: "key-7")

        #expect(completion == ReviewCompletion(next: .summary, highlightIds: []))
        #expect(api.completeCalls == ["se_7 key-7"])
    }
}
