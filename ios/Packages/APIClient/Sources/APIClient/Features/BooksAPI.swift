import Foundation

/// `GET /books`의 `status` 쿼리.
public enum BookStatus: String, Sendable, Hashable, Codable {
    case reading
    case finished
}

/// 책 한 권. 서재 목록과 책 추가가 쓴다.
public struct Book: Sendable, Equatable {
    public var id: String
    public var title: String
    public var author: String?
    public var highlightCount: Int
    /// 마지막으로 읽은 때. 읽은 적이 없으면 nil.
    public var lastReadAt: Date?

    public init(id: String, title: String, author: String?, highlightCount: Int, lastReadAt: Date? = nil) {
        self.id = id
        self.title = title
        self.author = author
        self.highlightCount = highlightCount
        self.lastReadAt = lastReadAt
    }
}

/// 커서 한 쪽.
public struct BookPage: Sendable {
    public var items: [Book]
    /// 마지막 쪽이면 nil. 불투명 값이라 받은 그대로 돌려준다.
    public var nextCursor: String?

    public init(items: [Book], nextCursor: String?) {
        self.items = items
        self.nextCursor = nextCursor
    }
}

/// 책 목록.
public protocol BooksAPI: Sendable {
    /// `cursor`와 `limit`은 nil이면 쿼리에 넣지 않는다.
    /// - Throws: `APIError`
    func books(status: BookStatus, cursor: String?, limit: Int?) async throws -> BookPage
}

extension APIService: BooksAPI {
    public func books(status: BookStatus, cursor: String?, limit: Int?) async throws -> BookPage {
        let output: Operations.bookList.Output
        do {
            output = try await client.bookList(
                query: .init(status: status.rawValue, cursor: cursor, limit: limit.map(String.init))
            )
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .ok(let ok):
            guard case .json(let body) = ok.body else { throw APIError.unexpected(status: 200) }
            return BookPage(items: body.items.map(Book.init(response:)), nextCursor: body.nextCursor)
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else { throw APIError.unexpected(status: statusCode) }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }
}

extension Book {
    init(response: Components.Schemas.BookResponse) {
        self.init(
            id: response.id,
            title: response.title,
            author: response.author,
            highlightCount: Int(response.highlightCount),
            lastReadAt: response.lastReadAt
        )
    }
}
