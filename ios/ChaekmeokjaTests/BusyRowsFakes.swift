import APIClient
import Foundation

@testable import Chaekmeokja

/// 처리 중 표시(SEO-231) 테스트가 쓰는 가짜. 있던 가짜를 감싸, 정한 호출을 문(`UploadGate`)에 세운 뒤 감싼 가짜가 답한다.
///
/// 테스트는 `gate.arrival()`로 "호출이 문에 섰다"를 기다리고(시계로 기다리지 않는다), 그동안의 화면 모델 값을 본 뒤
/// `gate.open()`으로 보낸다. 오지 않으면 끝나지 않으니 부르는 테스트에 `.timeLimit`를 둔다.

/// `GET /books` 가짜. `status`의 첫 쪽(cursor 없음)은 `firstPage` 문에, 다음 쪽(cursor 있음)은 `nextPage` 문에 세운다.
/// 다른 상태와 문을 주지 않은 쪽은 바로 `base`가 답한다.
final class GatedBookListAPI: BooksAPI, Sendable {
    let base: FakeBookListAPI
    private let status: BookStatus
    private let firstPage: UploadGate?
    private let nextPage: UploadGate?

    init(base: FakeBookListAPI, status: BookStatus, firstPage: UploadGate? = nil, nextPage: UploadGate? = nil) {
        self.base = base
        self.status = status
        self.firstPage = firstPage
        self.nextPage = nextPage
    }

    func books(status: BookStatus, cursor: String?, limit: Int?) async throws -> BookPage {
        if status == self.status {
            if cursor == nil, let firstPage { await firstPage.wait() }
            if cursor != nil, let nextPage { await nextPage.wait() }
        }
        return try await base.books(status: status, cursor: cursor, limit: limit)
    }
}

/// `ActionsAPI` 가짜. 해볼 것 목록의 첫 쪽(cursor 없음)은 `firstPage` 문에, 다음 쪽은 `nextPage` 문에 세운다.
/// 나머지는 `base`가 그대로 답한다.
final class GatedActionsAPI: ActionsAPI, Sendable {
    let base: FakeActionsAPI
    private let firstPage: UploadGate?
    private let nextPage: UploadGate?

    init(base: FakeActionsAPI, firstPage: UploadGate? = nil, nextPage: UploadGate? = nil) {
        self.base = base
        self.firstPage = firstPage
        self.nextPage = nextPage
    }

    func list(status: ActionStatus, bookId: String?, cursor: String?, limit: Int) async throws -> ActionPage {
        if status == .todo {
            if cursor == nil, let firstPage { await firstPage.wait() }
            if cursor != nil, let nextPage { await nextPage.wait() }
        }
        return try await base.list(status: status, bookId: bookId, cursor: cursor, limit: limit)
    }

    func actionDetail(id: String) async throws -> Action {
        try await base.actionDetail(id: id)
    }

    func update(id: String, content: String?, status: ActionStatus?) async throws -> Action {
        try await base.update(id: id, content: content, status: status)
    }

    func deleteAction(id: String) async throws {
        try await base.deleteAction(id: id)
    }

    func restoreAction(id: String) async throws -> Action {
        try await base.restoreAction(id: id)
    }
}

/// `POST /sessions` 가짜. 모든 호출을 `gate`에 세운 뒤 `base`가 답한다.
final class GatedSessionStartAPI: SessionStartAPI, Sendable {
    let base: FakeSessionStartAPI
    let gate: UploadGate

    init(base: FakeSessionStartAPI, gate: UploadGate) {
        self.base = base
        self.gate = gate
    }

    func startSession(bookId: String) async throws -> ReadingSession {
        await gate.wait()
        return try await base.startSession(bookId: bookId)
    }
}

/// `POST /books` 가짜. 모든 호출을 `gate`에 세운 뒤 `base`가 답한다.
final class GatedBookAddAPI: BookAddAPI, Sendable {
    let base: FakeBookAddAPI
    let gate: UploadGate

    init(base: FakeBookAddAPI, gate: UploadGate) {
        self.base = base
        self.gate = gate
    }

    func addBook(title: String, author: String?) async throws -> Book {
        await gate.wait()
        return try await base.addBook(title: title, author: author)
    }
}
