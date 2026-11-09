import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 같은 책 안내의 "책 보기" 테스트가 쓰는 가짜.

/// `POST /books` 가짜. 늘 같은 에러를 던지고 부른 수를 센다.
final class FakeThrowingBookAddAPI: BookAddAPI, Sendable {
    private let error: any Error & Sendable
    private let count = Mutex(0)

    init(_ error: any Error & Sendable) {
        self.error = error
    }

    var callCount: Int {
        count.withLock { $0 }
    }

    func addBook(title: String, author: String?) async throws -> Book {
        count.withLock { $0 += 1 }
        throw error
    }
}

/// `onOpenBook`으로 받은 책 ID.
@MainActor
final class OpenBookRecorder {
    private(set) var openedIds: [String] = []

    func record(_ id: String) {
        openedIds.append(id)
    }
}

enum BookAddDuplicateFixtures {
    static let withBookId = BookAddError.duplicate(existingBookId: "bk_1")
    static let withoutBookId = APIError.server(
        status: 409, code: "BOOK_DUPLICATE", message: "같은 책이 이미 있어요")
}
