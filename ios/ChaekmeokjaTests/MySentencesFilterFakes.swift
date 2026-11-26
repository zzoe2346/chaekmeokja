import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 책 거르기·검색 테스트가 쓰는 가짜와 도우미.

/// `GET /highlights` 가짜. 호출의 입력(`bookId`, `q`, `cursor`)마다 결과를 정해 두고, 받은 호출을 남긴다.
///
/// `hold`로 정한 입력의 호출은 `release`를 부를 때까지 끝나지 않는다. 멈춘 동안 그 호출의 작업이 취소되면
/// `cancelledCalls`에 남기고, 그래도 `release` 뒤에는 정한 결과를 돌려준다(늦게 온 응답).
final class KeyedHighlightListAPI: HighlightsAPI, Sendable {
    private struct State {
        var fallback: Result<HighlightPage, APIError>
        var responses: [(call: HighlightListCall, result: Result<HighlightPage, APIError>)] = []
        var holds: [HighlightListCall] = []
        var held: [(call: HighlightListCall, continuation: CheckedContinuation<Void, Never>)] = []
        var calls: [HighlightListCall] = []
        var cancelled: [HighlightListCall] = []
        var arrivalWaiters: [(call: HighlightListCall, continuation: CheckedContinuation<Void, Never>)] = []
    }

    private let state: Mutex<State>

    /// - Parameter fallback: 정해 두지 않은 입력에 돌려줄 결과.
    init(fallback: Result<HighlightPage, APIError>) {
        self.state = Mutex(State(fallback: fallback))
    }

    /// 받은 호출, 받은 순서대로.
    var calls: [HighlightListCall] {
        state.withLock { $0.calls }
    }

    var callCount: Int {
        state.withLock { $0.calls.count }
    }

    /// 멈춘 동안 취소된 호출.
    var cancelledCalls: [HighlightListCall] {
        state.withLock { $0.cancelled }
    }

    /// 이 입력으로 온 호출에 돌려줄 결과. 같은 입력을 다시 정하면 뒤의 것을 쓴다.
    func respond(
        bookId: String? = nil, query: String? = nil, cursor: String? = nil,
        with result: Result<HighlightPage, APIError>
    ) {
        let call = HighlightListCall(bookId: bookId, query: query, cursor: cursor)
        state.withLock { $0.responses.insert((call, result), at: 0) }
    }

    /// 이 입력으로 온 호출을 `release`까지 멈춘다.
    func hold(bookId: String? = nil, query: String? = nil, cursor: String? = nil) {
        let call = HighlightListCall(bookId: bookId, query: query, cursor: cursor)
        state.withLock { $0.holds.append(call) }
    }

    /// 이 입력으로 호출이 오면 돌아온다. 이미 왔으면 곧바로 돌아온다.
    /// 시계로 기다리지 않는다(전체 실행의 부하에서 한도를 넘었다, 2026-11-17 MY-02 V12).
    /// 오지 않으면 끝나지 않으니, 부르는 테스트에 `.timeLimit`를 둔다.
    func arrival(bookId: String? = nil, query: String? = nil, cursor: String? = nil) async {
        let call = HighlightListCall(bookId: bookId, query: query, cursor: cursor)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let arrivedAlready = state.withLock { state -> Bool in
                if state.calls.contains(call) { return true }
                state.arrivalWaiters.append((call, continuation))
                return false
            }
            if arrivedAlready { continuation.resume() }
        }
    }

    /// 이 입력으로 멈춘 호출을 끝내고, 뒤로 오는 같은 입력은 멈추지 않는다.
    func release(bookId: String? = nil, query: String? = nil, cursor: String? = nil) {
        let call = HighlightListCall(bookId: bookId, query: query, cursor: cursor)
        let toResume = state.withLock { state in
            state.holds.removeAll { $0 == call }
            let matching = state.held.filter { $0.call == call }.map(\.continuation)
            state.held.removeAll { $0.call == call }
            return matching
        }
        for continuation in toResume {
            continuation.resume()
        }
    }

    func list(bookId: String?, query: String?, cursor: String?) async throws -> HighlightPage {
        let call = HighlightListCall(bookId: bookId, query: query, cursor: cursor)
        let (result, shouldHold, arrived) = state.withLock { state in
            state.calls.append(call)
            let result = state.responses.first { $0.call == call }?.result ?? state.fallback
            let arrived = state.arrivalWaiters.filter { $0.call == call }.map(\.continuation)
            state.arrivalWaiters.removeAll { $0.call == call }
            return (result, state.holds.contains(call), arrived)
        }
        for waiter in arrived {
            waiter.resume()
        }
        if shouldHold {
            await withTaskCancellationHandler {
                await withCheckedContinuation { continuation in
                    let resumeNow = self.state.withLock { state in
                        guard state.holds.contains(call) else { return true }
                        state.held.append((call, continuation))
                        return false
                    }
                    if resumeNow { continuation.resume() }
                }
            } onCancel: {
                self.state.withLock { $0.cancelled.append(call) }
            }
        }
        return try result.get()
    }
}

enum MySentencesFilterFixtures {
    static let bookIdA = "bk_A"
    static let bookIdB = "bk_B"
    static let titleA = "아주 작은 습관의 힘"
    static let titleB = "데미안"

    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "찾을 수 없어요")
    static let searchTooLong = APIError.server(
        status: 422, code: "VALIDATION_FAILED", message: "검색어는 100자까지 쓸 수 있어요")

    static func book(_ id: String, _ title: String, count: Int) -> Book {
        Book(id: id, title: title, author: nil, highlightCount: count)
    }

    /// `hl_<시작>`부터 `count`개, 모두 `book`의 문장.
    static func highlights(from start: Int, count: Int, book: HighlightBookLabel) -> [Highlight] {
        MySentencesFixtures.highlights(from: start, count: count).map { highlight in
            Highlight(
                id: highlight.id, text: highlight.text, page: highlight.page, savedAt: highlight.savedAt, book: book)
        }
    }
}

/// 가짜를 넘긴 내 문장 화면 모델 하나. 시계는 2026-11-08 10:00(Asia/Seoul)에 고정한다.
@MainActor
struct MySentencesFilterHarness {
    let model: MySentencesModel
    let highlightsAPI: KeyedHighlightListAPI
    let booksAPI: FakeAllBooksAPI

    init(
        highlightsAPI: KeyedHighlightListAPI,
        booksAPI: FakeAllBooksAPI = FakeAllBooksAPI(.success(MySentencesFixtures.books)),
        bookId: String? = nil,
        searchDelay: Duration = .milliseconds(30)
    ) {
        self.highlightsAPI = highlightsAPI
        self.booksAPI = booksAPI
        let now = MySentencesFixtures.now
        self.model = MySentencesModel(
            store: DataStore(highlightsAPI: highlightsAPI, allBooksAPI: booksAPI),
            bookId: bookId,
            now: { now },
            timeZone: MySentencesFixtures.seoul,
            searchDelay: searchDelay
        )
    }

    /// `condition`이 참이 될 때까지, 길어야 5초 기다린다.
    func waitUntil(_ condition: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition(), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }
}

/// `GET /books` 가짜. 넣은 결과를 부른 차례대로 하나씩 돌려준다.
///
/// 첫 호출은 `releaseFirst()`를 부를 때까지 끝나지 않는다(늦게 온 앞 책 목록).
final class HeldFirstAllBooksAPI: AllBooksAPI, Sendable {
    private struct State {
        var results: [Result<BookPage, APIError>]
        var callCount = 0
        var released = false
        var held: CheckedContinuation<Void, Never>?
    }

    private let state: Mutex<State>

    init(_ results: Result<BookPage, APIError>...) {
        self.state = Mutex(State(results: results))
    }

    var callCount: Int {
        state.withLock { $0.callCount }
    }

    /// 멈춘 첫 호출을 끝낸다.
    func releaseFirst() {
        let held = state.withLock { state in
            state.released = true
            let held = state.held
            state.held = nil
            return held
        }
        held?.resume()
    }

    func allBooks(cursor: String?) async throws -> BookPage {
        let (index, result) = state.withLock { state in
            let index = state.callCount
            state.callCount += 1
            return (index, state.results[min(index, state.results.count - 1)])
        }
        if index == 0 {
            await withCheckedContinuation { continuation in
                let resumeNow = state.withLock { state in
                    if state.released { return true }
                    state.held = continuation
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        }
        return try result.get()
    }
}
