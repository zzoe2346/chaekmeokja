import APIClient
import Foundation

// 책 API가 없는 자리. `DataStore`의 기본값과 미리 보기, 다른 화면만 보는 테스트가 쓴다.

/// 책 목록 API가 없는 자리(미리 보기, 서재 칸만 보는 테스트).
struct NoBooksAPI: BooksAPI {
    func books(status: BookStatus, cursor: String?, limit: Int?) async throws -> BookPage {
        throw APIError.unexpected(status: 0)
    }
}

/// 전체 책 목록 API가 없는 자리.
struct NoAllBooksAPI: AllBooksAPI {
    func allBooks(cursor: String?) async throws -> BookPage {
        throw APIError.unexpected(status: 0)
    }
}

/// 책 상세 API가 없는 자리(미리 보기, 시작 분기만 보는 테스트).
struct NoBookDetailAPI: BookDetailAPI {
    func bookDetail(id: String) async throws -> BookDetail {
        throw APIError.unexpected(status: 0)
    }
}

/// 책 고치기 API가 없는 자리(미리 보기, 보기만 하는 테스트).
struct NoBookEditAPI: BookEditAPI {
    func updateBook(id: String, title: String?, author: BookAuthorChange, status: BookStatus?) async throws
        -> BookDetail
    {
        throw APIError.unexpected(status: 0)
    }

    func deleteBook(id: String) async throws {
        throw APIError.unexpected(status: 0)
    }
}
