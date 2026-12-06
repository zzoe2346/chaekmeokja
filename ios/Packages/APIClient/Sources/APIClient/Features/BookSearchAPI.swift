import Foundation

/// 책 검색(`GET /books/search`)으로 찾은 책 한 권. 서버가 카카오 책 검색에서 받아 준다.
public struct FoundBook: Sendable, Equatable, Identifiable {
    public var title: String
    public var authors: [String]
    public var publisher: String?
    public var isbn: String?
    /// 표지 그림 주소(https). 없으면 색 표지.
    public var coverUrl: URL?

    public var id: String { isbn ?? "\(title)|\(authors.joined(separator: ","))|\(publisher ?? "")" }

    public init(title: String, authors: [String], publisher: String? = nil, isbn: String? = nil, coverUrl: URL? = nil) {
        self.title = title
        self.authors = authors
        self.publisher = publisher
        self.isbn = isbn
        self.coverUrl = coverUrl
    }
}

/// 책 검색.
public protocol BookSearchAPI: Sendable {
    /// - Throws: `APIError`. 검색을 쓸 수 없으면 503 `BOOK_SEARCH_UNAVAILABLE`.
    func searchBooks(query: String) async throws -> [FoundBook]
}

extension APIService: BookSearchAPI {
    public func searchBooks(query: String) async throws -> [FoundBook] {
        let output: Operations.bookSearch.Output
        do {
            output = try await client.bookSearch(query: .init(query: query))
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .ok(let ok):
            guard case .json(let body) = ok.body else { throw APIError.unexpected(status: 200) }
            return body.items.map {
                FoundBook(
                    title: $0.title, authors: $0.authors, publisher: $0.publisher, isbn: $0.isbn,
                    coverUrl: $0.coverUrl.flatMap(URL.init(string:)))
            }
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else { throw APIError.unexpected(status: statusCode) }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }
}
