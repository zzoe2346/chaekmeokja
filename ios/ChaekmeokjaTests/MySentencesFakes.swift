import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 내 문장 테스트가 쓰는 가짜와 도우미.

/// `GET /highlights` 한 번의 입력.
struct HighlightListCall: Sendable, Equatable {
    let bookId: String?
    let query: String?
    let cursor: String?
}

/// `GET /highlights` 가짜. 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 호출을 남긴다.
///
/// `holdCursor`를 주면 그 커서로 온 호출은 `release()`를 부를 때까지 끝나지 않는다.
final class FakeHighlightListAPI: HighlightsAPI, Sendable {
    private struct State {
        var results: [Result<HighlightPage, APIError>]
        var calls: [HighlightListCall] = []
        var released = false
        var held: [CheckedContinuation<Void, Never>] = []
    }

    private let state: Mutex<State>
    private let holdCursor: String?

    init(holdCursor: String? = nil, _ results: Result<HighlightPage, APIError>...) {
        self.holdCursor = holdCursor
        self.state = Mutex(State(results: results))
    }

    /// 받은 호출, 받은 순서대로.
    var calls: [HighlightListCall] {
        state.withLock { $0.calls }
    }

    var callCount: Int {
        state.withLock { $0.calls.count }
    }

    /// 멈춰 둔 호출을 모두 끝낸다.
    func release() {
        let held = state.withLock { state in
            state.released = true
            let held = state.held
            state.held = []
            return held
        }
        for continuation in held {
            continuation.resume()
        }
    }

    func list(bookId: String?, query: String?, cursor: String?) async throws -> HighlightPage {
        let result = state.withLock { state in
            state.calls.append(HighlightListCall(bookId: bookId, query: query, cursor: cursor))
            if state.results.isEmpty {
                return Result<HighlightPage, APIError>.failure(
                    APIError.server(status: 500, code: "INTERNAL_ERROR", message: "넣은 쪽이 없어요"))
            }
            return state.results.count > 1 ? state.results.removeFirst() : state.results[0]
        }
        if let holdCursor, cursor == holdCursor {
            await withCheckedContinuation { continuation in
                let resumeNow = state.withLock { state in
                    if state.released { return true }
                    state.held.append(continuation)
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        }
        return try result.get()
    }
}

/// `GET /books`(상태 없음) 가짜. 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 커서를 남긴다.
final class FakeAllBooksAPI: AllBooksAPI, Sendable {
    private struct State {
        var results: [Result<BookPage, APIError>]
        var cursors: [String?] = []
    }

    private let state: Mutex<State>

    init(_ results: Result<BookPage, APIError>...) {
        self.state = Mutex(State(results: results))
    }

    /// 받은 커서, 받은 순서대로.
    var cursors: [String?] {
        state.withLock { $0.cursors }
    }

    func allBooks(cursor: String?) async throws -> BookPage {
        try state.withLock { state in
            state.cursors.append(cursor)
            guard !state.results.isEmpty else {
                throw APIError.server(status: 500, code: "INTERNAL_ERROR", message: "넣은 쪽이 없어요")
            }
            let result = state.results.count > 1 ? state.results.removeFirst() : state.results[0]
            return try result.get()
        }
    }
}

enum MySentencesFixtures {
    static let seoul = TimeZone(identifier: "Asia/Seoul")!
    /// 2026-11-08 10:00(Asia/Seoul)
    static let now = date("2026-11-08T10:00:00+09:00")
    static let offline = APIError.network(.notConnectedToInternet)
    static let serverError = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")

    static let bookA = HighlightBookLabel(id: "bk_A", title: "아주 작은 습관의 힘")
    static let bookB = HighlightBookLabel(id: "bk_B", title: "데미안")

    static func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    /// `highlightCount` 12, 9인 책 두 권, 한 쪽으로 끝.
    static let books = BookPage(
        items: [
            Book(id: "bk_A", title: "아주 작은 습관의 힘", author: "제임스 클리어", highlightCount: 12),
            Book(id: "bk_B", title: "데미안", author: nil, highlightCount: 9),
        ],
        nextCursor: nil
    )

    /// `hl_<시작>`부터 `count`개. 앞의 것이 더 최근.
    static func highlights(from start: Int, count: Int) -> [Highlight] {
        (start..<(start + count)).map { number in
            Highlight(
                id: "hl_\(number)",
                text: "문장 \(number)",
                page: number,
                savedAt: now.addingTimeInterval(-Double(number) * 60),
                book: bookA
            )
        }
    }

    static func page(_ items: [Highlight], nextCursor: String? = nil) -> HighlightPage {
        HighlightPage(items: items, nextCursor: nextCursor)
    }
}

/// 가짜를 넘긴 내 문장 화면 모델 하나. 시계는 2026-11-08 10:00(Asia/Seoul)에 고정한다.
@MainActor
struct MySentencesHarness {
    let model: MySentencesModel
    let highlightsAPI: FakeHighlightListAPI
    let booksAPI: FakeAllBooksAPI

    init(
        highlightsAPI: FakeHighlightListAPI,
        booksAPI: FakeAllBooksAPI = FakeAllBooksAPI(.success(MySentencesFixtures.books)),
        bookId: String? = nil
    ) {
        self.highlightsAPI = highlightsAPI
        self.booksAPI = booksAPI
        let now = MySentencesFixtures.now
        self.model = MySentencesModel(
            highlightsAPI: highlightsAPI,
            booksAPI: booksAPI,
            bookId: bookId,
            now: { now },
            timeZone: MySentencesFixtures.seoul
        )
    }

    /// `GET /highlights`가 `count`번 가짜에 닿을 때까지 기다린다.
    func waitForHighlightCalls(_ count: Int) async {
        var tries = 0
        while highlightsAPI.callCount < count, tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }
}
