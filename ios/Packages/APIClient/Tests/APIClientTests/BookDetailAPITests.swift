import APIClient
import Foundation
import Testing

@Suite
struct BookDetailAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-bookdetail-111", refreshToken: "refresh-bookdetail-111")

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

    private static func emptyPageJSON() -> String {
        """
        { "items": [], "nextCursor": null }
        """
    }

    /// 요청 경로를 경로와 쿼리 값으로 나눈다. 쿼리 순서는 보지 않는다.
    private static func split(_ path: String) throws -> (path: String, query: [String: String]) {
        let components = try #require(URLComponents(string: path))
        var query: [String: String] = [:]
        for item in components.queryItems ?? [] {
            query[item.name] = item.value
        }
        return (components.path, query)
    }

    @Test(
        "LIB-04 V20 BookDetailAPI.bookDetail(id:) → GET /books/{id}, 200 → BookDetail(상태, 저자 null, 수, 세션). HighlightsAPI.list(limit: 3) → GET /highlights?bookId=…&limit=3"
    )
    func detailRequestAndMapping() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                """
                {
                  "id": "bk_1", "title": "아주 작은 습관의 힘", "author": null, "status": "finished",
                  "highlightCount": 12, "actionCount": 5, "createdAt": "2026-10-01T00:00:00Z",
                  "lastReadAt": "2026-11-07T03:42:00Z", "sessionTotal": 25,
                  "sessions": [
                    { "id": "ses_2", "startedAt": "2026-11-07T03:00:00Z", "endedAt": "2026-11-07T03:42:00Z",
                      "readSeconds": 2520, "highlightCount": 4 },
                    { "id": "ses_1", "startedAt": "2025-12-30T03:00:00Z", "endedAt": "2025-12-30T03:01:59Z",
                      "readSeconds": 119, "highlightCount": 0 }
                  ]
                }
                """
            ),
            .json(200, Self.emptyPageJSON()),
        ])
        let service = Self.service(fake)

        let book = try await service.bookDetail(id: "bk_1")

        try #require(fake.requests.count == 1)
        let request = fake.requests[0]
        #expect(request.operationID == "bookDetailGet")
        #expect(request.method == .get)
        #expect(request.path == "/books/bk_1")
        #expect(request.header("Authorization") == "Bearer access-bookdetail-111")

        #expect(book.id == "bk_1")
        #expect(book.title == "아주 작은 습관의 힘")
        #expect(book.author == nil)
        #expect(book.status == .finished)
        #expect(book.highlightCount == 12)
        #expect(book.actionCount == 5)
        #expect(book.sessionTotal == 25)
        try #require(book.sessions.count == 2)
        #expect(book.sessions[0].id == "ses_2")
        #expect(book.sessions[0].startedAt == Self.date("2026-11-07T03:00:00Z"))
        #expect(book.sessions[0].endedAt == Self.date("2026-11-07T03:42:00Z"))
        #expect(book.sessions[0].readSeconds == 2520)
        #expect(book.sessions[0].highlightCount == 4)
        #expect(book.sessions[1].id == "ses_1")
        #expect(book.sessions[1].startedAt == Self.date("2025-12-30T03:00:00Z"))
        #expect(book.sessions[1].readSeconds == 119)
        #expect(book.sessions[1].highlightCount == 0)

        // 책 상세의 문장 3줄
        _ = try await service.list(bookId: "bk_1", query: nil, cursor: nil, limit: 3)

        try #require(fake.requests.count == 2)
        #expect(fake.requests[1].operationID == "highlightList")
        let url = try Self.split(fake.requests[1].path)
        #expect(url.path == "/highlights")
        #expect(url.query == ["bookId": "bk_1", "limit": "3"])
    }

    @Test(
        "LIB-04 V20 HighlightsAPI.list(limit: nil) → limit 쿼리 없음. 대조군: 있던 list(bookId:query:cursor:)도 limit 없음"
    )
    func highlightListWithoutLimit() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.emptyPageJSON()),
            .json(200, Self.emptyPageJSON()),
        ])
        let service = Self.service(fake)

        _ = try await service.list(bookId: "bk_1", query: nil, cursor: nil, limit: nil)
        _ = try await service.list(bookId: "bk_1", query: nil, cursor: nil)

        try #require(fake.requests.count == 2)
        #expect(try Self.split(fake.requests[0].path).query == ["bookId": "bk_1"])
        #expect(try Self.split(fake.requests[1].path).query == ["bookId": "bk_1"])
    }

    @Test("LIB-04 V25 BookDetailAPI.bookDetail 404 → APIError.server(status: 404) / 연결 실패 → APIError.network")
    func detailMapsErrors() async throws {
        let fake = FakeTransport(replies: [
            .json(404, Self.errorJSON(code: "NOT_FOUND", message: "책을 찾을 수 없어요")),
            .failure(URLError(.notConnectedToInternet)),
        ])
        let service = Self.service(fake)

        await #expect(throws: APIError.server(status: 404, code: "NOT_FOUND", message: "책을 찾을 수 없어요")) {
            _ = try await service.bookDetail(id: "bk_9")
        }
        await #expect(throws: APIError.network(.notConnectedToInternet)) {
            _ = try await service.bookDetail(id: "bk_9")
        }

        #expect(fake.requests.count == 2)
        #expect(fake.requests.allSatisfy { $0.method == .get && $0.path == "/books/bk_9" })
    }
}
