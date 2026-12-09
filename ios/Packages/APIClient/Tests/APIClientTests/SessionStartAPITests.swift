import APIClient
import Foundation
import Testing

@Suite
struct SessionStartAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-session-333", refreshToken: "refresh-session-333")

    private static func makeService(_ fake: FakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    private static func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    private static func bodyObject(_ request: RecordedRequest) throws -> [String: Any] {
        let data = try #require(request.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private static func bookJSON(id: String, lastReadAt: String?) -> String {
        let lastReadJSON = lastReadAt.map { "\"\($0)\"" } ?? "null"
        return """
            {
              "id": "\(id)", "title": "책 \(id)", "author": null, "status": "reading",
              "highlightCount": 0, "createdAt": "2026-10-01T00:00:00Z", "lastReadAt": \(lastReadJSON)
            }
            """
    }

    @Test(
        "SES-01 V1 GET /books?status=reading의 첫 책 lastReadAt \"2026-11-08T12:00:00Z\" → Book.lastReadAt 그 시각. 대조군: lastReadAt null → nil"
    )
    func booksCarryLastReadAt() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                """
                { "items": [\(Self.bookJSON(id: "bk_1", lastReadAt: "2026-11-08T12:00:00Z")),
                            \(Self.bookJSON(id: "bk_2", lastReadAt: nil))],
                  "nextCursor": null }
                """
            )
        ])
        let service = Self.makeService(fake)

        let page = try await service.books(status: .reading, cursor: nil, limit: 20)

        try #require(page.items.count == 2)
        #expect(page.items[0].lastReadAt == Self.date("2026-11-08T12:00:00Z"))
        // 대조군: null
        #expect(page.items[1].lastReadAt == nil)
    }

    @Test(
        "SES-01 V3 책을 누름 → POST /sessions 본문 bookId가 그 책, 201 → 새 세션"
    )
    func startSessionPostsBookId() async throws {
        let fake = FakeTransport(replies: [
            .json(
                201,
                """
                { "id": "se_new", "bookId": "bk_2", "status": "open",
                  "startedAt": "2026-11-09T01:00:00Z", "endedAt": null, "endedReason": null,
                  "readSeconds": null, "photoCount": 0, "scan": false }
                """
            )
        ])
        let service = Self.makeService(fake)

        let session = try await service.startSession(bookId: "bk_2")

        let request = try #require(fake.requests.first)
        #expect(fake.callCount == 1)
        #expect(request.method == .post)
        #expect(request.path == "/sessions")
        #expect(request.header("Authorization") == "Bearer access-session-333")
        let body = try Self.bodyObject(request)
        #expect(body["bookId"] as? String == "bk_2")
        #expect(
            session
                == ReadingSession(
                    id: "se_new",
                    bookId: "bk_2",
                    status: .open,
                    startedAt: Self.date("2026-11-09T01:00:00Z"),
                    endedAt: nil,
                    photoCount: 0
                ))
    }

    @Test(
        "SES-01 V5 409 SESSION_ALREADY_OPEN details.sessionId \"se_a\" → SessionStartError.alreadyOpen(\"se_a\") / 404 → APIError.server(404). 대조군: 500 → APIError.server(500)"
    )
    func startSessionErrors() async throws {
        let fake = FakeTransport(replies: [
            .json(
                409,
                #"{ "code": "SESSION_ALREADY_OPEN", "message": "이미 읽는 중인 책이 있어요", "details": { "sessionId": "se_a", "bookId": "bk_1" } }"#
            ),
            .json(404, #"{ "code": "NOT_FOUND", "message": "찾을 수 없어요" }"#),
            .json(500, #"{ "code": "INTERNAL", "message": "잠시 뒤에 다시 해 주세요" }"#),
        ])
        let service = Self.makeService(fake)

        await #expect(throws: SessionStartError.alreadyOpen(sessionId: "se_a")) {
            _ = try await service.startSession(bookId: "bk_2")
        }

        await #expect(throws: APIError.server(status: 404, code: "NOT_FOUND", message: "찾을 수 없어요")) {
            _ = try await service.startSession(bookId: "bk_9")
        }

        // 대조군: 500
        await #expect(throws: APIError.server(status: 500, code: "INTERNAL", message: "잠시 뒤에 다시 해 주세요")) {
            _ = try await service.startSession(bookId: "bk_2")
        }

        #expect(fake.callCount == 3)
    }
}
