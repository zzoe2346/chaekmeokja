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
    /// 책 검색에서 고른 책의 ISBN, 출판사, 표지 주소를 함께 넣는다. `found`가 nil이면 위와 같다.
    func addBook(title: String, author: String?, found: FoundBook?) async throws -> Book
}

extension BookAddAPI {
    /// 검색을 모르는 가짜와 옛 구현은 고른 책 정보를 버리고 제목과 저자만 넣는다.
    public func addBook(title: String, author: String?, found: FoundBook?) async throws -> Book {
        try await addBook(title: title, author: author)
    }
}

extension APIService: BookAddAPI {
    public func addBook(title: String, author: String?) async throws -> Book {
        try await addBook(title: title, author: author, found: nil)
    }

    public func addBook(title: String, author: String?, found: FoundBook?) async throws -> Book {
        let output: Operations.bookAdd.Output
        do {
            output = try await client.bookAdd(
                body: .json(
                    .init(
                        author: author, coverUrl: found?.coverUrl?.absoluteString, isbn: found?.isbn,
                        publisher: found?.publisher, title: title)))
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
