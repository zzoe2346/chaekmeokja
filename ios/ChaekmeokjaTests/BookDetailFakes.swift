import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 책 상세 테스트가 쓰는 가짜와 도우미.

/// `GET /books/{id}` 가짜. 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 id를 남긴다.
final class FakeBookDetailAPI: BookDetailAPI, Sendable {
    private struct State {
        var results: [Result<BookDetail, APIError>]
        var calls: [String] = []
    }

    private let state: Mutex<State>

    init(_ results: Result<BookDetail, APIError>...) {
        self.state = Mutex(State(results: results))
    }

    /// 받은 `GET /books/{id}`의 id, 받은 순서대로.
    var calls: [String] {
        state.withLock { $0.calls }
    }

    func bookDetail(id: String) async throws -> BookDetail {
        let result: Result<BookDetail, APIError> = state.withLock { state in
            state.calls.append(id)
            if state.results.isEmpty { return .failure(BookDetailFixtures.noReply) }
            return state.results.count > 1 ? state.results.removeFirst() : state.results[0]
        }
        return try result.get()
    }
}

/// 책 상세의 `GET /highlights` 한 번의 입력. `limit`이 없는 옛 메서드로 오면 `limit`이 nil이다.
struct BookHighlightListCall: Sendable, Equatable {
    let bookId: String?
    let query: String?
    let cursor: String?
    let limit: Int?
}

/// 책 상세의 `GET /highlights` 가짜. 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 호출을 남긴다.
final class FakeBookHighlightsAPI: HighlightsAPI, Sendable {
    private struct State {
        var results: [Result<HighlightPage, APIError>]
        var calls: [BookHighlightListCall] = []
    }

    private let state: Mutex<State>

    init(_ results: Result<HighlightPage, APIError>...) {
        self.state = Mutex(State(results: results))
    }

    /// 받은 호출, 받은 순서대로.
    var calls: [BookHighlightListCall] {
        state.withLock { $0.calls }
    }

    func list(bookId: String?, query: String?, cursor: String?) async throws -> HighlightPage {
        try record(BookHighlightListCall(bookId: bookId, query: query, cursor: cursor, limit: nil))
    }

    func list(bookId: String?, query: String?, cursor: String?, limit: Int?) async throws -> HighlightPage {
        try record(BookHighlightListCall(bookId: bookId, query: query, cursor: cursor, limit: limit))
    }

    private func record(_ call: BookHighlightListCall) throws -> HighlightPage {
        let result: Result<HighlightPage, APIError> = state.withLock { state in
            state.calls.append(call)
            if state.results.isEmpty { return .failure(BookDetailFixtures.noReply) }
            return state.results.count > 1 ? state.results.removeFirst() : state.results[0]
        }
        return try result.get()
    }
}

/// 책 상세 화면 모델이 쌓은 경로를 남긴다.
@MainActor
final class BookDetailRecorder {
    var routes: [AppRoute] = []
}

enum BookDetailFixtures {
    static let seoul = TimeZone(identifier: "Asia/Seoul")!
    static let utc = TimeZone(identifier: "UTC")!
    /// 2026-11-08 10:00(Asia/Seoul)
    static let now = date("2026-11-08T10:00:00+09:00")
    static let offline = APIError.network(.notConnectedToInternet)
    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "책을 찾을 수 없어요")
    static let noReply = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "넣은 결과가 없어요")

    static func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    static func session(
        _ id: String,
        startedAt: Date = date("2026-11-07T03:00:00Z"),
        readSeconds: Int = 600,
        highlightCount: Int = 2
    ) -> BookSession {
        BookSession(
            id: id,
            startedAt: startedAt,
            endedAt: startedAt.addingTimeInterval(TimeInterval(readSeconds)),
            readSeconds: readSeconds,
            highlightCount: highlightCount
        )
    }

    /// `ses_<시작>`부터 `count`개.
    static func sessions(from start: Int, count: Int) -> [BookSession] {
        (start..<(start + count)).map { session("ses_\($0)") }
    }

    static func book(
        id: String = "bk_1",
        title: String = "아주 작은 습관의 힘",
        author: String? = "제임스 클리어",
        status: BookStatus = .reading,
        highlightCount: Int = 0,
        actionCount: Int = 0,
        sessions: [BookSession] = [],
        sessionTotal: Int? = nil
    ) -> BookDetail {
        BookDetail(
            id: id,
            title: title,
            author: author,
            status: status,
            highlightCount: highlightCount,
            actionCount: actionCount,
            sessionTotal: sessionTotal ?? sessions.count,
            sessions: sessions
        )
    }

    /// `hl_<시작>`부터 `count`개, 쪽은 번호와 같다.
    static func highlights(from start: Int, count: Int, bookId: String = "bk_1") -> [Highlight] {
        (start..<(start + count)).map { number in
            Highlight(
                id: "hl_\(number)",
                text: "문장 \(number)",
                page: number,
                savedAt: now.addingTimeInterval(-Double(number) * 60),
                book: HighlightBookLabel(id: bookId, title: "아주 작은 습관의 힘")
            )
        }
    }

    static func highlightPage(_ items: [Highlight]) -> HighlightPage {
        HighlightPage(items: items, nextCursor: nil)
    }

    static func actionPage(_ items: [Action], todo: Int, done: Int) -> ActionPage {
        ActionPage(items: items, nextCursor: nil, counts: ActionCounts(todo: todo, done: done))
    }

    static let emptyActions = actionPage([], todo: 0, done: 0)
}

/// 가짜를 넘긴 책 상세 화면 모델 하나. 시계는 2026-11-08 10:00(Asia/Seoul)에 고정한다.
@MainActor
struct BookDetailHarness {
    let model: BookDetailModel
    let bookDetailAPI: FakeBookDetailAPI
    let highlightsAPI: FakeBookHighlightsAPI
    let actionsAPI: FakeActionsAPI
    let recorder: BookDetailRecorder

    init(
        id: String = "bk_1",
        bookDetailAPI: FakeBookDetailAPI,
        highlightsAPI: FakeBookHighlightsAPI = FakeBookHighlightsAPI(.success(BookDetailFixtures.highlightPage([]))),
        actionsAPI: FakeActionsAPI = FakeActionsAPI(
            todo: [.success(BookDetailFixtures.emptyActions)], done: [.success(BookDetailFixtures.emptyActions)]),
        now: Date = BookDetailFixtures.now,
        timeZone: TimeZone = BookDetailFixtures.seoul,
        shortSessionSeconds: Int? = nil
    ) {
        self.bookDetailAPI = bookDetailAPI
        self.highlightsAPI = highlightsAPI
        self.actionsAPI = actionsAPI
        let recorder = BookDetailRecorder()
        self.recorder = recorder
        self.model = BookDetailModel(
            id: id,
            bookDetailAPI: bookDetailAPI,
            highlightsAPI: highlightsAPI,
            actionsAPI: actionsAPI,
            shortSessionSeconds: shortSessionSeconds,
            openRoute: { route in recorder.routes.append(route) },
            now: { now },
            timeZone: timeZone
        )
    }
}
