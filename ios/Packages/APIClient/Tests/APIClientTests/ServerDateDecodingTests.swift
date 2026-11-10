import APIClient
import Foundation
import Testing

/// QA1-01: 서버가 보내는 소수 초 시각(마이크로초)을 생성 클라이언트가 읽는지 본다.
/// 실제 서버 응답 모양 그대로 쓴다(`docs/dev/qa/2026-11-10-simulator.md`).
@Suite
struct ServerDateDecodingTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-date-111", refreshToken: "refresh-date-111")

    private static func service(_ fake: FakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    @Test("LIB-01 QA1-01 GET /books 응답의 시각이 마이크로초까지 있어도 책 목록을 읽는다")
    func booksWithMicroseconds() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                """
                {"items":[{"id":"bk_1","title":"하이","author":null,"status":"reading","highlightCount":0,
                "lastReadAt":"2026-11-10T11:45:34.433522Z","createdAt":"2026-11-10T11:38:24.718783Z"}],
                "nextCursor":null}
                """
            )
        ])

        let page = try await Self.service(fake).books(status: .reading, cursor: nil, limit: 20)

        let book = try #require(page.items.first)
        #expect(book.id == "bk_1")
        let lastReadAt = try #require(book.lastReadAt)
        #expect(abs(lastReadAt.timeIntervalSince1970 - 1_794_311_134.433522) < 0.001)
    }

    @Test("SES-01 QA1-01 GET /sessions/{id} 응답의 startedAt이 마이크로초까지 있어도 세션을 읽는다")
    func sessionWithMicroseconds() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                """
                {"id":"se_1","bookId":"bk_1","status":"open","startedAt":"2026-11-10T11:44:59.138293Z",
                "endedAt":null,"endedReason":null,"photoCount":0,"readSeconds":null}
                """
            )
        ])

        let session = try await Self.service(fake).session(id: "se_1")

        #expect(session.id == "se_1")
        #expect(abs(session.startedAt.timeIntervalSince1970 - 1_794_311_099.138293) < 0.001)
    }

    @Test("SES-01 QA1-01 소수 초가 없는 시각도 그대로 읽는다")
    func sessionWithoutFraction() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                """
                {"id":"se_2","bookId":"bk_1","status":"open","startedAt":"2026-11-10T11:44:59Z",
                "endedAt":null,"endedReason":null,"photoCount":0,"readSeconds":null}
                """
            )
        ])

        let session = try await Self.service(fake).session(id: "se_2")

        #expect(session.startedAt.timeIntervalSince1970 == 1_794_311_099)
    }
}
