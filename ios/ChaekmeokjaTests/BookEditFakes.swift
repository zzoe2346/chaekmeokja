import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 책 고치기·상태 바꾸기·지우기 테스트가 쓰는 가짜와 도우미.

/// `updateBook`의 `author`를 비교할 수 있게 옮긴 값.
enum BookAuthorCall: Sendable, Equatable {
    case keep
    case clear
    case set(String)

    init(_ change: BookAuthorChange) {
        switch change {
        case .keep: self = .keep
        case .clear: self = .clear
        case .set(let value): self = .set(value)
        }
    }
}

/// `PATCH /books/{id}` 한 번의 입력.
struct BookUpdateCall: Sendable, Equatable {
    let id: String
    let title: String?
    let author: BookAuthorCall
    let status: BookStatus?
}

/// `PATCH /books/{id}`·`DELETE /books/{id}` 가짜.
///
/// - 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 입력을 남긴다.
/// - `deletes`의 nil은 204.
/// - `holdDeletes`면 `deleteBook`은 `releaseDeletes()`를 부를 때까지 끝나지 않는다.
final class FakeBookEditAPI: BookEditAPI, Sendable {
    private struct State {
        var updates: [Result<BookDetail, APIError>]
        var deletes: [APIError?]
        var updateCalls: [BookUpdateCall] = []
        var deleteCalls: [String] = []
        var released = false
        var held: [CheckedContinuation<Void, Never>] = []
    }

    private let state: Mutex<State>
    private let holdDeletes: Bool

    init(
        updates: [Result<BookDetail, APIError>] = [],
        deletes: [APIError?] = [],
        holdDeletes: Bool = false
    ) {
        self.state = Mutex(State(updates: updates, deletes: deletes))
        self.holdDeletes = holdDeletes
    }

    var updateCalls: [BookUpdateCall] {
        state.withLock { $0.updateCalls }
    }

    var deleteCalls: [String] {
        state.withLock { $0.deleteCalls }
    }

    /// 멈춰 둔 `deleteBook`을 끝낸다.
    func releaseDeletes() {
        let held = state.withLock { state in
            state.released = true
            let held = state.held
            state.held = []
            return held
        }
        for continuation in held { continuation.resume() }
    }

    func updateBook(id: String, title: String?, author: BookAuthorChange, status: BookStatus?) async throws
        -> BookDetail
    {
        let result: Result<BookDetail, APIError> = state.withLock { state in
            state.updateCalls.append(
                BookUpdateCall(id: id, title: title, author: BookAuthorCall(author), status: status))
            if state.updates.isEmpty { return .failure(BookDetailFixtures.noReply) }
            return state.updates.count > 1 ? state.updates.removeFirst() : state.updates[0]
        }
        return try result.get()
    }

    func deleteBook(id: String) async throws {
        let error: APIError? = state.withLock { state in
            state.deleteCalls.append(id)
            if state.deletes.isEmpty { return BookDetailFixtures.noReply }
            return state.deletes.count > 1 ? state.deletes.removeFirst() : state.deletes[0]
        }
        if holdDeletes {
            await withCheckedContinuation { continuation in
                let resumeNow = state.withLock { state in
                    if state.released { return true }
                    state.held.append(continuation)
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        }
        if let error { throw error }
    }
}

/// 책 상세가 부른 `onBookChanged`·`onDeleted` 수.
@MainActor
final class BookEditRecorder {
    var bookChangedCount = 0
    var deletedCount = 0
}

enum BookEditFixtures {
    static let duplicate = APIError.server(status: 409, code: "BOOK_DUPLICATE", message: "같은 책이 이미 있어요")
    static let validation = APIError.server(
        status: 422, code: "VALIDATION_FAILED", message: "제목은 100자까지 쓸 수 있어요")
    static let openSession = APIError.server(
        status: 409, code: "BOOK_HAS_OPEN_SESSION", message: "열린 세션이 있어요")
    static let notFound = BookDetailFixtures.notFound
}

/// 책 고치기 가짜를 넘긴 책 상세 화면 모델 하나. 시계는 2026-11-08 10:00(Asia/Seoul)에 고정한다.
///
/// `onBookChanged`·`onDeleted`를 주면 `recorder`에 센 뒤 그것도 부른다.
@MainActor
struct BookEditHarness {
    let model: BookDetailModel
    let bookDetailAPI: FakeBookDetailAPI
    let bookEditAPI: FakeBookEditAPI
    let recorder: BookEditRecorder

    init(
        id: String = "bk_1",
        book: BookDetail = BookDetailFixtures.book(),
        bookEditAPI: FakeBookEditAPI,
        titleMaxLength: Int? = nil,
        authorMaxLength: Int? = nil,
        onBookChanged: (@MainActor () -> Void)? = nil,
        onDeleted: (@MainActor () -> Void)? = nil
    ) {
        let bookDetailAPI = FakeBookDetailAPI(.success(book))
        self.bookDetailAPI = bookDetailAPI
        self.bookEditAPI = bookEditAPI
        let recorder = BookEditRecorder()
        self.recorder = recorder
        self.model = BookDetailModel(
            id: id,
            store: DataStore(
                highlightsAPI: FakeBookHighlightsAPI(.success(BookDetailFixtures.highlightPage([]))),
                bookDetailAPI: bookDetailAPI,
                bookEditAPI: bookEditAPI,
                actionsAPI: FakeActionsAPI(
                    todo: [.success(BookDetailFixtures.emptyActions)], done: [.success(BookDetailFixtures.emptyActions)]
                )
            ),
            titleMaxLength: titleMaxLength,
            authorMaxLength: authorMaxLength,
            openRoute: { _ in },
            onBookChanged: {
                recorder.bookChangedCount += 1
                onBookChanged?()
            },
            onDeleted: {
                recorder.deletedCount += 1
                onDeleted?()
            },
            now: { BookDetailFixtures.now },
            timeZone: BookDetailFixtures.seoul
        )
    }

    /// `DELETE /books/{id}`가 `count`번 가짜에 닿을 때까지 기다린다.
    func waitForDeleteCalls(_ count: Int) async {
        var tries = 0
        while bookEditAPI.deleteCalls.count < count, tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }

    /// 다른 작업이 돌 틈을 준다.
    func settle() async {
        for _ in 0..<200 {
            await Task.yield()
        }
    }
}
