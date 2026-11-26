import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// `DataStore`의 해보기 테스트가 쓰는 가짜와 도우미(SEO-159). 책 가짜는 `DataStoreBookFakes.swift`, 문장 가짜는
/// `DataStoreHighlightFakes.swift`.

/// 해보기 서버 가짜. `GET /actions`, `GET /actions/{id}`, `PATCH`, `DELETE`, `POST …/restore`를 한 서버 상태로 답한다.
///
/// - 해보기마다 책 ID를 서버가 안다(응답의 `Action`에는 없다). `GET /actions?bookId=`는 그 책의 것만 돌려준다.
///   출처 문장도 같은 책의 문장이라 두 판단이 어긋나지 않는다.
/// - 응답은 요청이 닿은 때의 서버 상태로 만든다. 멈춘 요청은 풀린 뒤에도 그때의 값(옛 값)을 돌려준다.
/// - 종류마다 호출에 1부터 번호를 매기고, `hold`로 정한 번호는 `release`까지 끝나지 않는다.
/// - `arrival`은 그 종류의 호출이 그 수만큼 닿으면 돌아온다(시계로 기다리지 않는다).
final class StoreFakeActionServer: ActionsAPI, Sendable {
    enum Kind: Sendable, Hashable {
        /// `GET /actions`
        case list
        /// `GET /actions/{id}`
        case detail
        /// `PATCH /actions/{id}`
        case update
        /// `DELETE /actions/{id}`
        case delete
        /// `POST /actions/{id}/restore`
        case restore
    }

    struct ListCall: Sendable, Equatable {
        let status: ActionStatus
        let bookId: String?
    }

    struct UpdateCall: Sendable, Equatable {
        let id: String
        let content: String?
        let status: ActionStatus?
    }

    /// 서버의 해보기 하나와 그 책.
    struct Stored: Sendable {
        var action: Action
        let bookId: String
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
        var actions: [Stored]
        var deleted: [Stored] = []
        var counts: [Kind: Int] = [:]
        var listCalls: [ListCall] = []
        var detailIDs: [String] = []
        var updateCalls: [UpdateCall] = []
        var deleteIDs: [String] = []
        var restoreIDs: [String] = []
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
    }

    private let state: Mutex<State>

    init(_ actions: [Stored] = StoreActionFixtures.actions) {
        self.state = Mutex(State(actions: actions))
    }

    // MARK: 정하기

    /// 다음 `PATCH`들의 결과. 성공이면 서버 해보기를 고치고 고친 것을 돌려준다.
    func scriptUpdate(_ results: Result<Void, APIError>...) {
        state.withLock { $0.updateResults.append(contentsOf: results) }
    }

    /// 다음 `DELETE`들의 결과. 성공이면 서버에서 뺀다(되살릴 수 있게 따로 둔다).
    func scriptDelete(_ results: Result<Void, APIError>...) {
        state.withLock { $0.deleteResults.append(contentsOf: results) }
    }

    /// 책을 지운 서버처럼 그 책의 해보기를 뺀다.
    func dropBook(_ bookId: String) {
        state.withLock { $0.actions.removeAll { $0.bookId == bookId } }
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

    /// GET 두 종류(`list`, `detail`)의 호출 수 합.
    var getCount: Int { callCount(.list) + callCount(.detail) }

    var listCalls: [ListCall] { state.withLock { $0.listCalls } }
    var detailIDs: [String] { state.withLock { $0.detailIDs } }
    var updateCalls: [UpdateCall] { state.withLock { $0.updateCalls } }
    var deleteIDs: [String] { state.withLock { $0.deleteIDs } }
    var restoreIDs: [String] { state.withLock { $0.restoreIDs } }

    // MARK: API

    func list(status: ActionStatus, bookId: String?, cursor: String?, limit: Int) async throws -> ActionPage {
        try await call(.list) { state in
            state.listCalls.append(ListCall(status: status, bookId: bookId))
            let mine = state.actions.filter { bookId == nil || $0.bookId == bookId }.map(\.action)
            let counts = ActionCounts(
                todo: mine.filter { $0.status == .todo }.count, done: mine.filter { $0.status == .done }.count)
            let items = Array(mine.filter { $0.status == status }.prefix(limit))
            return .success(ActionPage(items: items, nextCursor: nil, counts: counts))
        }
    }

    func actionDetail(id: String) async throws -> Action {
        try await call(.detail) { state in
            state.detailIDs.append(id)
            guard let stored = state.actions.first(where: { $0.action.id == id }) else {
                return .failure(StoreActionFixtures.notFound)
            }
            return .success(stored.action)
        }
    }

    func update(id: String, content: String?, status: ActionStatus?) async throws -> Action {
        try await call(.update) { state in
            state.updateCalls.append(UpdateCall(id: id, content: content, status: status))
            if !state.updateResults.isEmpty, case .failure(let error) = state.updateResults.removeFirst() {
                return .failure(error)
            }
            guard let index = state.actions.firstIndex(where: { $0.action.id == id }) else {
                return .failure(StoreActionFixtures.notFound)
            }
            if let content { state.actions[index].action.content = content }
            if let status {
                state.actions[index].action.status = status
                state.actions[index].action.doneAt = status == .done ? StoreFixtures.now : nil
            }
            return .success(state.actions[index].action)
        }
    }

    func deleteAction(id: String) async throws {
        try await call(.delete) { state -> Result<Void, APIError> in
            state.deleteIDs.append(id)
            if !state.deleteResults.isEmpty, case .failure(let error) = state.deleteResults.removeFirst() {
                return .failure(error)
            }
            guard let index = state.actions.firstIndex(where: { $0.action.id == id }) else {
                return .failure(StoreActionFixtures.notFound)
            }
            state.deleted.append(state.actions.remove(at: index))
            return .success(())
        }
    }

    func restoreAction(id: String) async throws -> Action {
        try await call(.restore) { state in
            state.restoreIDs.append(id)
            guard let index = state.deleted.firstIndex(where: { $0.action.id == id }) else {
                return .failure(StoreActionFixtures.notFound)
            }
            let restored = state.deleted.remove(at: index)
            state.actions.append(restored)
            state.actions.sort { $0.action.id < $1.action.id }
            return .success(restored.action)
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

enum StoreActionFixtures {
    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "해보기를 찾을 수 없어요")

    /// 해보기 넷. `act_1`·`act_2`(해볼 것)와 `act_3`(해본 것)은 `bk_1`, `act_4`(해볼 것)는 `bk_2`의 것.
    /// 출처 문장은 `StoreFixtures.highlights`와 맞춘다(`act_N`은 `hl_N`에서 나옴).
    static let actions: [StoreFakeActionServer.Stored] = [
        .init(action: todo("act_1", content: "물 한 잔 마시기", from: 1), bookId: "bk_1"),
        .init(action: todo("act_2", content: "책상 정리하기", from: 2), bookId: "bk_1"),
        .init(action: done("act_3", content: "산책 10분", from: 3), bookId: "bk_1"),
        .init(action: todo("act_4", content: "일기 쓰기", from: 4), bookId: "bk_2"),
    ]

    /// `hl_1`의 문장 상세. 그 문장에서 나온 해보기 `act_1`(해볼 것)이 있다.
    static let highlightOneDetail = HighlightDetail(
        id: "hl_1", text: "문장 1", page: 1, savedAt: StoreFixtures.now.addingTimeInterval(-60),
        book: StoreFixtures.bookOne, photoId: "ph_hl_1",
        actions: [HighlightAction(id: "act_1", content: "물 한 잔 마시기", status: "todo")])

    static func todo(_ id: String, content: String, from highlight: Int) -> Action {
        Action(
            id: id, content: content, status: .todo, savedAt: StoreFixtures.now.addingTimeInterval(-3600),
            doneAt: nil, sources: [source(highlight)])
    }

    static func done(_ id: String, content: String, from highlight: Int) -> Action {
        Action(
            id: id, content: content, status: .done, savedAt: StoreFixtures.now.addingTimeInterval(-7200),
            doneAt: StoreFixtures.now.addingTimeInterval(-3600), sources: [source(highlight)])
    }

    /// `hl_N`(`StoreFixtures.highlights`)에서 나온 출처.
    static func source(_ highlight: Int) -> ActionSource {
        ActionSource(
            highlightId: "hl_\(highlight)", text: "문장 \(highlight)", page: highlight,
            bookTitle: highlight <= 3 ? StoreFixtures.bookOne.title : StoreFixtures.bookTwo.title, deleted: false)
    }

    /// 해보기·책·문장 서버를 여덟 API에 모두 넘긴 `DataStore`.
    @MainActor
    static func store(
        _ actions: StoreFakeActionServer,
        books: StoreFakeBookServer = StoreFakeBookServer(),
        highlights: StoreFakeHighlightServer = StoreFakeHighlightServer(StoreFixtures.highlights)
    ) -> DataStore {
        DataStore(
            highlightsAPI: highlights, highlightDetailAPI: highlights, highlightEditAPI: highlights,
            booksAPI: books, allBooksAPI: books, bookDetailAPI: books, bookEditAPI: books, actionsAPI: actions)
    }
}
