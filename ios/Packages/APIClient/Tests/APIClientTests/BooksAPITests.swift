import APIClient
import Foundation
import Testing

@Suite
struct BooksAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-books-111", refreshToken: "refresh-books-111")

    private static func bookJSON(id: String, title: String, author: String?, status: String, count: Int) -> String {
        let authorJSON = author.map { "\"\($0)\"" } ?? "null"
        return """
            {
              "id": "\(id)", "title": "\(title)", "author": \(authorJSON), "status": "\(status)",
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
        "LIB-01 V23 APIService.books(status: .reading)에 GET /books?status=reading 200 → items가 Book으로, nextCursor가 그대로. cursor 주면 cursor 쿼리"
    )
    func readingBooksQueryAndMapping() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                Self.pageJSON(
                    items: [
                        Self.bookJSON(
                            id: "bk_1", title: "아주 작은 습관의 힘", author: "제임스 클리어", status: "reading", count: 12),
                        Self.bookJSON(id: "bk_2", title: "데미안", author: nil, status: "reading", count: 0),
                    ],
                    nextCursor: "r1"
                )
            ),
            .json(200, Self.pageJSON(items: [], nextCursor: nil)),
        ])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        let page = try await service.books(status: .reading, cursor: nil, limit: nil)

        let first = try #require(fake.requests.first)
        #expect(first.operationID == "bookList")
        #expect(first.method == .get)
        #expect(first.header("Authorization") == "Bearer access-books-111")
        let firstURL = try Self.split(first.path)
        #expect(firstURL.path == "/books")
        #expect(firstURL.query["status"] == "reading")
        #expect(firstURL.query["cursor"] == nil)

        #expect(
            page.items == [
                Book(id: "bk_1", title: "아주 작은 습관의 힘", author: "제임스 클리어", highlightCount: 12),
                Book(id: "bk_2", title: "데미안", author: nil, highlightCount: 0),
            ])
        #expect(page.nextCursor == "r1")

        // 다음 쪽: cursor를 넘긴다. 마지막 쪽은 nextCursor nil
        let last = try await service.books(status: .reading, cursor: "r1", limit: nil)

        try #require(fake.requests.count == 2)
        let secondURL = try Self.split(fake.requests[1].path)
        #expect(secondURL.path == "/books")
        #expect(secondURL.query["status"] == "reading")
        #expect(secondURL.query["cursor"] == "r1")
        #expect(last.items.isEmpty)
        #expect(last.nextCursor == nil)
    }

    @Test(
        "LIB-01 V24 APIService.books(status: .finished, limit: 20) → GET /books?status=finished&limit=20. cursor c1 → cursor=c1"
    )
    func finishedBooksQuery() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                Self.pageJSON(
                    items: [Self.bookJSON(id: "bk_9", title: "어린 왕자", author: nil, status: "finished", count: 3)],
                    nextCursor: "c1"
                )
            ),
            .json(200, Self.pageJSON(items: [], nextCursor: nil)),
        ])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        let page = try await service.books(status: .finished, cursor: nil, limit: 20)

        let firstURL = try Self.split(try #require(fake.requests.first).path)
        #expect(firstURL.path == "/books")
        #expect(firstURL.query == ["status": "finished", "limit": "20"])
        #expect(page.items == [Book(id: "bk_9", title: "어린 왕자", author: nil, highlightCount: 3)])
        #expect(page.nextCursor == "c1")

        _ = try await service.books(status: .finished, cursor: "c1", limit: 20)

        try #require(fake.requests.count == 2)
        let secondURL = try Self.split(fake.requests[1].path)
        #expect(secondURL.query == ["status": "finished", "limit": "20", "cursor": "c1"])
    }
}
