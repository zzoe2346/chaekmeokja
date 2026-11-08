import APIClient
import Foundation
import Testing

@Suite
struct HighlightsAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-highlights-111", refreshToken: "refresh-highlights-111")

    private static func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    private static func highlightJSON(id: String, text: String, page: Int?, savedAt: String, book: String?) -> String {
        let pageJSON = page.map(String.init) ?? "null"
        return """
            {
              "id": "\(id)", "text": "\(text)", "page": \(pageJSON), "savedAt": "\(savedAt)",
              "book": \(book ?? "null"), "markType": "underline", "sentenceCount": 1
            }
            """
    }

    private static func bookJSON(id: String, title: String, status: String, count: Int) -> String {
        """
        {
          "id": "\(id)", "title": "\(title)", "author": null, "status": "\(status)",
          "highlightCount": \(count), "createdAt": "2026-10-01T00:00:00Z", "lastReadAt": null
        }
        """
    }

    private static func pageJSON(items: [String], nextCursor: String?) -> String {
        let cursorJSON = nextCursor.map { "\"\($0)\"" } ?? "null"
        return """
            { "items": [\(items.joined(separator: ","))], "nextCursor": \(cursorJSON) }
            """
    }

    /// 요청 경로를 경로와 (풀어 쓴) 쿼리 값으로 나눈다. 쿼리 순서는 보지 않는다.
    private static func split(_ path: String) throws -> (path: String, query: [String: String]) {
        let components = try #require(URLComponents(string: path))
        var query: [String: String] = [:]
        for item in components.queryItems ?? [] {
            query[item.name] = item.value
        }
        return (components.path, query)
    }

    /// 요청 경로의 쿼리 값을 퍼센트 인코딩 그대로.
    private static func encodedQuery(_ path: String) throws -> [String: String] {
        let components = try #require(URLComponents(string: path))
        var query: [String: String] = [:]
        for item in components.percentEncodedQueryItems ?? [] {
            query[item.name] = item.value
        }
        return query
    }

    @Test(
        "MY-01 V56 HighlightsAPI.list(bookId: \"bk_1\", query: \"기억\", cursor: \"c1\") → 요청 GET /highlights?bookId=bk_1&q=%EA%B8%B0%EC%96%B5&cursor=c1, 응답 항목이 앱 모델로(page null, book null 포함)"
    )
    func listQueryAndMapping() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                Self.pageJSON(
                    items: [
                        Self.highlightJSON(
                            id: "hl_3", text: "작은 습관이 큰 차이를 만든다", page: 132, savedAt: "2026-11-08T00:30:00Z",
                            book: "{ \"id\": \"bk_1\", \"title\": \"아주 작은 습관의 힘\" }"),
                        Self.highlightJSON(
                            id: "hl_2", text: "기억은 다시 쓰인다", page: nil, savedAt: "2026-11-07T03:00:00Z",
                            book: "{ \"id\": \"bk_1\", \"title\": \"아주 작은 습관의 힘\" }"),
                        Self.highlightJSON(
                            id: "hl_1", text: "책 없는 기억", page: 7, savedAt: "2026-11-05T03:00:00Z", book: nil),
                    ],
                    nextCursor: "c2"
                )
            )
        ])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        let page = try await service.list(bookId: "bk_1", query: "기억", cursor: "c1")

        try #require(fake.requests.count == 1)
        let request = fake.requests[0]
        #expect(request.operationID == "highlightList")
        #expect(request.method == .get)
        #expect(request.header("Authorization") == "Bearer access-highlights-111")
        let url = try Self.split(request.path)
        #expect(url.path == "/highlights")
        #expect(url.query == ["bookId": "bk_1", "q": "기억", "cursor": "c1"])
        #expect(try Self.encodedQuery(request.path)["q"] == "%EA%B8%B0%EC%96%B5")

        #expect(
            page.items == [
                Highlight(
                    id: "hl_3", text: "작은 습관이 큰 차이를 만든다", page: 132,
                    savedAt: Self.date("2026-11-08T00:30:00Z"),
                    book: HighlightBookLabel(id: "bk_1", title: "아주 작은 습관의 힘")),
                Highlight(
                    id: "hl_2", text: "기억은 다시 쓰인다", page: nil,
                    savedAt: Self.date("2026-11-07T03:00:00Z"),
                    book: HighlightBookLabel(id: "bk_1", title: "아주 작은 습관의 힘")),
                Highlight(
                    id: "hl_1", text: "책 없는 기억", page: 7,
                    savedAt: Self.date("2026-11-05T03:00:00Z"),
                    book: nil),
            ])
        #expect(page.nextCursor == "c2")
    }

    @Test("MY-01 HighlightsAPI.list(bookId: nil, query: nil, cursor: nil) → GET /highlights 쿼리 없음(limit도 보내지 않음)")
    func listWithoutQuery() async throws {
        let fake = FakeTransport(replies: [.json(200, Self.pageJSON(items: [], nextCursor: nil))])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        let page = try await service.list(bookId: nil, query: nil, cursor: nil)

        try #require(fake.requests.count == 1)
        let url = try Self.split(fake.requests[0].path)
        #expect(url.path == "/highlights")
        #expect(url.query.isEmpty)
        #expect(page.items.isEmpty)
        #expect(page.nextCursor == nil)
    }

    @Test("MY-01 AllBooksAPI.allBooks → GET /books에 status 쿼리 없음. cursor b1 → cursor=b1")
    func allBooksWithoutStatus() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                Self.pageJSON(
                    items: [
                        Self.bookJSON(id: "bk_1", title: "아주 작은 습관의 힘", status: "reading", count: 12),
                        Self.bookJSON(id: "bk_2", title: "데미안", status: "finished", count: 9),
                    ],
                    nextCursor: "b1"
                )
            ),
            .json(200, Self.pageJSON(items: [], nextCursor: nil)),
        ])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        let first = try await service.allBooks(cursor: nil)

        try #require(fake.requests.count == 1)
        #expect(fake.requests[0].operationID == "bookList")
        let firstURL = try Self.split(fake.requests[0].path)
        #expect(firstURL.path == "/books")
        #expect(firstURL.query.isEmpty)
        #expect(
            first.items == [
                Book(id: "bk_1", title: "아주 작은 습관의 힘", author: nil, highlightCount: 12),
                Book(id: "bk_2", title: "데미안", author: nil, highlightCount: 9),
            ])
        #expect(first.nextCursor == "b1")

        let last = try await service.allBooks(cursor: "b1")

        try #require(fake.requests.count == 2)
        let secondURL = try Self.split(fake.requests[1].path)
        #expect(secondURL.path == "/books")
        #expect(secondURL.query == ["cursor": "b1"])
        #expect(last.items.isEmpty)
        #expect(last.nextCursor == nil)
    }
}
