import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// `DataStore`의 책 테스트가 쓰는 가짜와 도우미(SEO-158). 문장 가짜는 `DataStoreHighlightFakes.swift`.

/// 책 서버 가짜. `GET /books?status`, `GET /books`, `GET /books/{id}`, `PATCH`, `DELETE`를 한 서버 상태로 답한다.
///
/// - 응답은 요청이 닿은 때의 서버 상태로 만든다. 멈춘 요청은 풀린 뒤에도 그때의 값(옛 값)을 돌려준다.
/// - `script…`로 넣은 결과가 있으면 서버 상태 대신 그것을 차례로 돌려준다.
/// - 종류마다 호출에 1부터 번호를 매기고, `hold`로 정한 번호는 `release`까지 끝나지 않는다.
/// - `arrival`은 그 종류의 호출이 그 수만큼 닿으면 돌아온다(시계로 기다리지 않는다).
final class StoreFakeBookServer: BooksAPI, AllBooksAPI, BookDetailAPI, BookEditAPI, Sendable {
    enum Kind: Sendable, Hashable {
        /// `GET /books?status`
        case list
        /// `GET /books`(status 없이)
        case all
        /// `GET /books/{id}`
        case detail
        /// `PATCH /books/{id}`
        case update
        /// `DELETE /books/{id}`
        case delete
    }

    struct UpdateCall: Sendable, Equatable {
        let id: String
        let title: String?
        let author: BookAuthorChange
        let status: BookStatus?
    }

    private struct Waiter {
        let kind: Kind
        let count: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private struct Held {
        let kind: Kind
        let number: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private struct State {
        var books: [BookDetail]
        var lastReadAt: [String: Date]
        var counts: [Kind: Int] = [:]
        var listStatuses: [BookStatus] = []
        var detailIDs: [String] = []
        var updateCalls: [UpdateCall] = []
        var deleteIDs: [String] = []
        var listResults: [Result<BookPage, APIError>] = []
        var allResults: [Result<BookPage, APIError>] = []
        var detailResults: [Result<BookDetail, APIError>] = []
        var updateResults: [Result<Void, APIError>] = []
        var deleteResults: [Result<Void, APIError>] = []
        var holds: [Kind: Set<Int>] = [:]
        var holdFrom: [Kind: Int] = [:]
        var released: [Kind: Set<Int>] = [:]
        var held: [Held] = []
        var waiters: [Waiter] = []

        func isHeld(_ kind: Kind, _ number: Int) -> Bool {
            if released[kind]?.contains(number) == true { return false }
            if holds[kind]?.contains(number) == true { return true }
            if let from = holdFrom[kind], number >= from { return true }
            return false
        }

        func listItem(_ book: BookDetail) -> Book {
            Book(
                id: book.id, title: book.title, author: book.author, highlightCount: book.highlightCount,
                lastReadAt: lastReadAt[book.id])
        }
    }

    private let state: Mutex<State>

    init(
        _ books: [BookDetail] = StoreBookFixtures.books,
        lastReadAt: [String: Date] = StoreBookFixtures.lastReadAt
    ) {
        self.state = Mutex(State(books: books, lastReadAt: lastReadAt))
    }

    // MARK: 정하기

    /// 다음 `GET /books?status`들에 돌려줄 결과.
    func scriptList(_ results: Result<BookPage, APIError>...) {
        state.withLock { $0.listResults.append(contentsOf: results) }
    }

    /// 다음 `GET /books`(status 없이)들에 돌려줄 결과.
    func scriptAll(_ results: Result<BookPage, APIError>...) {
        state.withLock { $0.allResults.append(contentsOf: results) }
    }

    /// 다음 `GET /books/{id}`들에 돌려줄 결과.
    func scriptDetail(_ results: Result<BookDetail, APIError>...) {
        state.withLock { $0.detailResults.append(contentsOf: results) }
    }

    /// 다음 `PATCH`들의 결과. 성공이면 서버 책을 고치고 고친 상세를 돌려준다.
    func scriptUpdate(_ results: Result<Void, APIError>...) {
        state.withLock { $0.updateResults.append(contentsOf: results) }
    }

    /// 다음 `DELETE`들의 결과. 성공이면 서버에서 뺀다.
    func scriptDelete(_ results: Result<Void, APIError>...) {
        state.withLock { $0.deleteResults.append(contentsOf: results) }
    }

    /// 다른 기기에서 고친 것처럼 서버 제목만 바꾼다.
    func setServerTitle(id: String, _ title: String) {
        state.withLock { state in
            guard let index = state.books.firstIndex(where: { $0.id == id }) else { return }
            state.books[index].title = title
        }
    }

    // MARK: 멈추기

    /// 이 종류의 `number`번째 호출을 `release`까지 멈춘다.
    func hold(_ kind: Kind, call number: Int) {
        state.withLock { state in
            _ = state.holds[kind, default: []].insert(number)
        }
    }

    /// 이 종류의 다음 호출부터 모두 `releaseAll`까지 멈춘다.
    func holdFromNextCall(_ kinds: Kind...) {
        state.withLock { state in
            for kind in kinds {
                state.holdFrom[kind] = (state.counts[kind] ?? 0) + 1
            }
        }
    }

    /// 이 종류의 `number`번째 호출을 끝낸다. 아직 닿지 않았으면 닿을 때 멈추지 않는다.
    func release(_ kind: Kind, call number: Int) {
        let toResume = state.withLock { state in
            _ = state.released[kind, default: []].insert(number)
            let matching = state.held.filter { $0.kind == kind && $0.number == number }.map(\.continuation)
            state.held.removeAll { $0.kind == kind && $0.number == number }
            return matching
        }
        for continuation in toResume {
            continuation.resume()
        }
    }

    /// 멈춘 호출을 모두 끝내고, 뒤로는 멈추지 않는다.
    func releaseAll() {
        let toResume = state.withLock { state in
            state.holds = [:]
            state.holdFrom = [:]
            let all = state.held.map(\.continuation)
            state.held = []
            return all
        }
        for continuation in toResume {
            continuation.resume()
        }
    }

    /// 이 종류의 호출이 `count`번 닿으면 돌아온다. 이미 닿았으면 곧바로 돌아온다.
    /// 오지 않으면 끝나지 않으니, 부르는 테스트에 `.timeLimit`를 둔다.
    func arrival(_ kind: Kind, calls count: Int) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let arrivedAlready = state.withLock { state -> Bool in
                if (state.counts[kind] ?? 0) >= count { return true }
                state.waiters.append(Waiter(kind: kind, count: count, continuation: continuation))
                return false
            }
            if arrivedAlready { continuation.resume() }
        }
    }

    // MARK: 받은 호출

    func callCount(_ kind: Kind) -> Int {
        state.withLock { $0.counts[kind] ?? 0 }
    }

    /// GET 세 종류(`list`, `all`, `detail`)의 호출 수 합.
    var getCount: Int { callCount(.list) + callCount(.all) + callCount(.detail) }

    var listStatuses: [BookStatus] { state.withLock { $0.listStatuses } }
    var detailIDs: [String] { state.withLock { $0.detailIDs } }
    var updateCalls: [UpdateCall] { state.withLock { $0.updateCalls } }
    var deleteIDs: [String] { state.withLock { $0.deleteIDs } }

    // MARK: API

    func books(status: BookStatus, cursor: String?, limit: Int?) async throws -> BookPage {
        try await call(.list) { state in
            state.listStatuses.append(status)
            if !state.listResults.isEmpty { return state.listResults.removeFirst() }
            var items = state.books.filter { $0.status == status }.map(state.listItem)
            if let limit { items = Array(items.prefix(limit)) }
            return .success(BookPage(items: items, nextCursor: nil))
        }
    }

    func allBooks(cursor: String?) async throws -> BookPage {
        try await call(.all) { state in
            if !state.allResults.isEmpty { return state.allResults.removeFirst() }
            return .success(BookPage(items: state.books.map(state.listItem), nextCursor: nil))
        }
    }

    func bookDetail(id: String) async throws -> BookDetail {
        try await call(.detail) { state in
            state.detailIDs.append(id)
            if !state.detailResults.isEmpty { return state.detailResults.removeFirst() }
            guard let book = state.books.first(where: { $0.id == id }) else {
                return .failure(StoreBookFixtures.notFound)
            }
            return .success(book)
        }
    }

    func updateBook(id: String, title: String?, author: BookAuthorChange, status: BookStatus?) async throws
        -> BookDetail
    {
        try await call(.update) { state in
            state.updateCalls.append(UpdateCall(id: id, title: title, author: author, status: status))
            if !state.updateResults.isEmpty, case .failure(let error) = state.updateResults.removeFirst() {
                return .failure(error)
            }
            guard let index = state.books.firstIndex(where: { $0.id == id }) else {
                return .failure(StoreBookFixtures.notFound)
            }
            if let title { state.books[index].title = title }
            switch author {
            case .keep: break
            case .clear: state.books[index].author = nil
            case .set(let value): state.books[index].author = value
            }
            if let status { state.books[index].status = status }
            return .success(state.books[index])
        }
    }

    func deleteBook(id: String) async throws {
        try await call(.delete) { state -> Result<Void, APIError> in
            state.deleteIDs.append(id)
            let result = state.deleteResults.isEmpty ? .success(()) : state.deleteResults.removeFirst()
            if case .success = result { state.books.removeAll { $0.id == id } }
            return result
        }
    }

    /// 요청이 닿은 때의 상태로 결과를 정하고, 멈출 번호면 풀릴 때까지 기다린다.
    private func call<T: Sendable>(
        _ kind: Kind, _ respond: (inout State) -> Result<T, APIError>
    ) async throws -> T {
        let (number, result, arrived, shouldHold) = state.withLock { state in
            let number = (state.counts[kind] ?? 0) + 1
            state.counts[kind] = number
            let result = respond(&state)
            let arrived = state.waiters.filter { $0.kind == kind && $0.count <= number }.map(\.continuation)
            state.waiters.removeAll { $0.kind == kind && $0.count <= number }
            return (number, result, arrived, state.isHeld(kind, number))
        }
        for waiter in arrived {
            waiter.resume()
        }
        if shouldHold {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                let resumeNow = state.withLock { state -> Bool in
                    guard state.isHeld(kind, number) else { return true }
                    state.held.append(Held(kind: kind, number: number, continuation: continuation))
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        }
        return try result.get()
    }
}

enum StoreBookFixtures {
    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "책을 찾을 수 없어요")
    static let openSession = APIError.server(
        status: 409, code: "BOOK_HAS_OPEN_SESSION", message: "읽는 중인 세션이 있어요")
    static let duplicate = APIError.server(status: 409, code: "BOOK_DUPLICATE", message: "이미 서재에 있는 책이에요")

    /// `bk_1`·`bk_2`는 읽는 중, `bk_3`은 다 읽음. 문장은 `StoreFixtures.highlights`와 맞춘다(`bk_1` 3개, `bk_2` 1개).
    static let books: [BookDetail] = [
        BookDetail(
            id: "bk_1", title: "아주 작은 습관의 힘", author: "제임스 클리어", status: .reading, highlightCount: 3,
            actionCount: 0, sessionTotal: 0, sessions: []),
        BookDetail(
            id: "bk_2", title: "데미안", author: "헤르만 헤세", status: .reading, highlightCount: 1, actionCount: 0,
            sessionTotal: 0, sessions: []),
        BookDetail(
            id: "bk_3", title: "어린 왕자", author: nil, status: .finished, highlightCount: 0, actionCount: 0,
            sessionTotal: 0, sessions: []),
    ]

    /// `bk_1`만 읽은 적이 있다(책 고르기의 "마지막으로 읽은 책").
    static let lastReadAt: [String: Date] = ["bk_1": StoreFixtures.now.addingTimeInterval(-3600)]

    /// 고치기·지우기 전 서버 책 그대로인 `GET /books?status=reading`(옛 값).
    static let oldReadingPage = BookPage(
        items: [
            Book(
                id: "bk_1", title: "아주 작은 습관의 힘", author: "제임스 클리어", highlightCount: 3,
                lastReadAt: StoreFixtures.now.addingTimeInterval(-3600)),
            Book(id: "bk_2", title: "데미안", author: "헤르만 헤세", highlightCount: 1),
        ],
        nextCursor: nil)

    /// `GET /library`. 읽는 책 `bk_1`·`bk_2`, 다 읽은 책 1권.
    static let library = Library(
        pending: [],
        pendingTotal: 0,
        readingBooks: [
            Library.ReadingBook(id: "bk_1", title: "아주 작은 습관의 힘", highlightCount: 3),
            Library.ReadingBook(id: "bk_2", title: "데미안", highlightCount: 1),
        ],
        readingBookTotal: 2,
        todayReview: nil,
        recentHighlights: [],
        finishedBookCount: 1
    )

    /// 책 서버와 문장 서버를 일곱 API에, 해보기 가짜를 해보기 API에 넘긴 `DataStore`. 책 상세(S15)가 해보기 칸을 부른다.
    @MainActor
    static func store(
        _ books: StoreFakeBookServer,
        highlights: StoreFakeHighlightServer = StoreFakeHighlightServer(StoreFixtures.highlights),
        actions: any ActionsAPI
    ) -> DataStore {
        DataStore(
            highlightsAPI: highlights, highlightDetailAPI: highlights, highlightEditAPI: highlights,
            booksAPI: books, allBooksAPI: books, bookDetailAPI: books, bookEditAPI: books, actionsAPI: actions)
    }

    /// 책 서버와 문장 서버를 일곱 API에 모두 넘긴 `DataStore`.
    @MainActor
    static func store(
        _ books: StoreFakeBookServer,
        highlights: StoreFakeHighlightServer = StoreFakeHighlightServer(StoreFixtures.highlights)
    ) -> DataStore {
        DataStore(
            highlightsAPI: highlights, highlightDetailAPI: highlights, highlightEditAPI: highlights,
            booksAPI: books, allBooksAPI: books, bookDetailAPI: books, bookEditAPI: books)
    }
}
