import Foundation

/// 책 추가.
public protocol BookAddAPI: Sendable {
    /// `author`가 nil이면 본문에 넣지 않는다.
    /// - Throws: `APIError`. 같은 책이 있으면 409 `BOOK_DUPLICATE`
    func addBook(title: String, author: String?) async throws -> Book
}

extension APIService: BookAddAPI {
    public func addBook(title: String, author: String?) async throws -> Book {
        let output: Operations.bookAdd.Output
        do {
            output = try await client.bookAdd(body: .json(.init(author: author, title: title)))
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .created(let created):
            guard case .json(let body) = created.body else { throw APIError.unexpected(status: 201) }
            return Book(response: body)
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else { throw APIError.unexpected(status: statusCode) }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }
}
