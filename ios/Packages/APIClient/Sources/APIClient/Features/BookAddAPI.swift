import Foundation

/// 책 추가가 같은 책으로 막혔을 때, 그 책의 ID를 알면 던진다.
public enum BookAddError: Error, Equatable, Sendable {
    /// 409 `BOOK_DUPLICATE`의 `details.bookId`.
    case duplicate(existingBookId: String?)
}

/// 책 추가.
public protocol BookAddAPI: Sendable {
    /// `author`가 nil이면 본문에 넣지 않는다.
    /// - Throws: 같은 책이 있고 `details.bookId`가 오면 `BookAddError.duplicate`.
    ///   `details`가 없거나 깨졌으면 `APIError` 409 `BOOK_DUPLICATE`(전과 같다). 그 밖은 `APIError`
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
            if statusCode == 409, body.code == "BOOK_DUPLICATE",
                let bookId = body.details?.value["bookId"] as? String
            {
                throw BookAddError.duplicate(existingBookId: bookId)
            }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }
}
