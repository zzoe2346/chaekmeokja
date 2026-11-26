import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 책 상세 독서 시작(LIB-07) 테스트가 쓰는 가짜와 도우미.

/// `PATCH /books/{id}`를 `release()`까지 멈춰 두는 가짜. 넣은 결과를 차례로 돌려준다(하나 남으면 계속).
///
/// `deleteBook`은 멈추지 않고 500을 던진다.
final class HeldBookUpdateAPI: BookEditAPI, Sendable {
    private struct State {
        var updates: [Result<BookDetail, APIError>]
        var updateCount = 0
        var released = false
        var held: [CheckedContinuation<Void, Never>] = []
    }

    private let state: Mutex<State>

    init(_ updates: Result<BookDetail, APIError>...) {
        self.state = Mutex(State(updates: updates))
    }

    /// 가짜에 닿은 `PATCH` 수.
    var updateCount: Int {
        state.withLock { $0.updateCount }
    }

    /// 멈춰 둔 `PATCH`를 모두 끝낸다. 뒤에 오는 것은 멈추지 않는다.
    func release() {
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
            state.updateCount += 1
            if state.updates.isEmpty { return .failure(BookDetailFixtures.noReply) }
            return state.updates.count > 1 ? state.updates.removeFirst() : state.updates[0]
        }
        await withCheckedContinuation { continuation in
            let resumeNow = state.withLock { state in
                if state.released { return true }
                state.held.append(continuation)
                return false
            }
            if resumeNow { continuation.resume() }
        }
        return try result.get()
    }

    func deleteBook(id: String) async throws {
        throw BookDetailFixtures.noReply
    }
}

/// 세션 시작 가짜와 책 고치기 가짜를 넘긴 책 상세 화면 모델 하나. 시계는 2026-11-08 10:00(Asia/Seoul)에 고정한다.
@MainActor
struct BookDetailStartHarness {
    let model: BookDetailModel
    let bookDetailAPI: FakeBookDetailAPI
    let sessionStartAPI: FakeSessionStartAPI
    let presented: SessionPresentRecorder

    init(
        id: String = "bk_1",
        bookDetailAPI: FakeBookDetailAPI,
        bookEditAPI: any BookEditAPI = FakeBookEditAPI(),
        sessionStartAPI: FakeSessionStartAPI = FakeSessionStartAPI(.started(sessionId: "ses_new"))
    ) {
        self.bookDetailAPI = bookDetailAPI
        self.sessionStartAPI = sessionStartAPI
        let presented = SessionPresentRecorder()
        self.presented = presented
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
            openRoute: { _ in },
            now: { BookDetailFixtures.now },
            timeZone: BookDetailFixtures.seoul,
            sessionStartAPI: sessionStartAPI,
            presentSession: { route in presented.record(route) }
        )
    }
}

enum BookDetailStartWaiting {
    /// `condition`이 참이 될 때까지 기다린다(넉넉히 양보한 뒤 그만둔다).
    @MainActor
    static func until(_ condition: () -> Bool) async {
        var tries = 0
        while !condition(), tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }

    /// 뒤에서 도는 일이 있으면 끝나도록 넉넉히 양보한다. "더 부르지 않음"을 볼 때 쓴다.
    @MainActor
    static func settle() async {
        for _ in 0..<200 {
            await Task.yield()
        }
    }
}
