import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 해보기 목록 테스트가 쓰는 가짜와 도우미.

/// `GET /actions` 한 번의 입력.
struct ActionListCall: Sendable, Equatable {
    let status: ActionStatus
    let bookId: String?
    let cursor: String?
    let limit: Int
}

/// `PATCH /actions/{id}` 한 번의 입력.
struct ActionUpdateCall: Sendable, Equatable {
    let id: String
    let content: String?
    let status: ActionStatus?
}

/// `ActionsAPI` 가짜.
///
/// - `list`: 상태마다 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 호출을 남긴다.
/// - `update`: 넣은 결과를 차례로 돌려준다(하나 남으면 계속). 넣은 것이 없으면 받은 상태로 바꾼 해보기를 돌려준다.
/// - `holdUpdates`면 `update`는 `releaseUpdates()`를 부를 때까지 끝나지 않는다.
/// - `deleteAction`·`restoreAction`: 넣은 결과를 차례로 돌려준다(하나 남으면 계속). 넣은 것이 없으면
///   지우기는 성공(204), 되살리기는 그 id의 해볼 것을 돌려준다.
/// - `actionDetail`: 넣은 결과를 차례로 돌려준다(하나 남으면 계속). 넣은 것이 없으면 500.
final class FakeActionsAPI: ActionsAPI, Sendable {
    private struct State {
        var todoResults: [Result<ActionPage, APIError>]
        var doneResults: [Result<ActionPage, APIError>]
        var updateResults: [Result<Action, APIError>]
        var listCalls: [ActionListCall] = []
        var updateCalls: [ActionUpdateCall] = []
        var deleteResults: [Result<Void, APIError>] = []
        var restoreResults: [Result<Action, APIError>] = []
        var deleteCalls: [String] = []
        var restoreCalls: [String] = []
        var detailResults: [Result<Action, APIError>] = []
        var detailCalls: [String] = []
        var released = false
        var held: [CheckedContinuation<Void, Never>] = []
    }

    private let state: Mutex<State>
    private let holdUpdates: Bool

    init(
        todo: [Result<ActionPage, APIError>],
        done: [Result<ActionPage, APIError>] = [],
        updates: [Result<Action, APIError>] = [],
        deletes: [Result<Void, APIError>] = [],
        restores: [Result<Action, APIError>] = [],
        details: [Result<Action, APIError>] = [],
        holdUpdates: Bool = false
    ) {
        self.holdUpdates = holdUpdates
        self.state = Mutex(State(todoResults: todo, doneResults: done, updateResults: updates))
        state.withLock { state in
            state.deleteResults = deletes
            state.restoreResults = restores
            state.detailResults = details
        }
    }

    /// 받은 `DELETE /actions/{id}`의 id, 받은 순서대로.
    var deleteCalls: [String] {
        state.withLock { $0.deleteCalls }
    }

    /// 받은 `POST /actions/{id}/restore`의 id, 받은 순서대로.
    var restoreCalls: [String] {
        state.withLock { $0.restoreCalls }
    }

    func deleteAction(id: String) async throws {
        let result: Result<Void, APIError> = state.withLock { state in
            state.deleteCalls.append(id)
            if state.deleteResults.isEmpty { return .success(()) }
            return state.deleteResults.count > 1 ? state.deleteResults.removeFirst() : state.deleteResults[0]
        }
        try result.get()
    }

    func restoreAction(id: String) async throws -> Action {
        let result: Result<Action, APIError> = state.withLock { state in
            state.restoreCalls.append(id)
            if state.restoreResults.isEmpty { return .success(ActionListFixtures.todo(id)) }
            return state.restoreResults.count > 1 ? state.restoreResults.removeFirst() : state.restoreResults[0]
        }
        return try result.get()
    }

    /// 받은 `GET /actions/{id}`의 id, 받은 순서대로.
    var detailCalls: [String] {
        state.withLock { $0.detailCalls }
    }

    func actionDetail(id: String) async throws -> Action {
        let result: Result<Action, APIError> = state.withLock { state in
            state.detailCalls.append(id)
            if state.detailResults.isEmpty { return .failure(ActionListFixtures.noReply) }
            return state.detailResults.count > 1 ? state.detailResults.removeFirst() : state.detailResults[0]
        }
        return try result.get()
    }

    /// 받은 `GET /actions`, 받은 순서대로.
    var listCalls: [ActionListCall] {
        state.withLock { $0.listCalls }
    }

    /// 받은 `GET /actions` 중 한 상태의 것.
    func listCalls(_ status: ActionStatus) -> [ActionListCall] {
        listCalls.filter { $0.status == status }
    }

    /// 받은 `PATCH /actions/{id}`, 받은 순서대로.
    var updateCalls: [ActionUpdateCall] {
        state.withLock { $0.updateCalls }
    }

    /// 멈춰 둔 `update`를 모두 끝낸다.
    func releaseUpdates() {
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

    func list(status: ActionStatus, bookId: String?, cursor: String?, limit: Int) async throws -> ActionPage {
        try state.withLock { state in
            state.listCalls.append(ActionListCall(status: status, bookId: bookId, cursor: cursor, limit: limit))
            let result: Result<ActionPage, APIError>
            switch status {
            case .todo:
                guard !state.todoResults.isEmpty else { throw ActionListFixtures.noReply }
                result =
                    state.todoResults.count > 1 ? state.todoResults.removeFirst() : state.todoResults[0]
            case .done:
                guard !state.doneResults.isEmpty else { throw ActionListFixtures.noReply }
                result =
                    state.doneResults.count > 1 ? state.doneResults.removeFirst() : state.doneResults[0]
            }
            return try result.get()
        }
    }

    func update(id: String, content: String?, status: ActionStatus?) async throws -> Action {
        let result: Result<Action, APIError> = state.withLock { state in
            state.updateCalls.append(ActionUpdateCall(id: id, content: content, status: status))
            if state.updateResults.isEmpty {
                let done = status == .done
                return .success(
                    Action(
                        id: id,
                        content: content ?? "해보기 \(id)",
                        status: status ?? .todo,
                        savedAt: ActionListFixtures.date("2026-11-01T03:00:00Z"),
                        doneAt: done ? ActionListFixtures.now : nil,
                        sources: []
                    ))
            }
            return state.updateResults.count > 1 ? state.updateResults.removeFirst() : state.updateResults[0]
        }
        if holdUpdates {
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

enum ActionListFixtures {
    static let seoul = TimeZone(identifier: "Asia/Seoul")!
    /// 2026-11-08 10:00(Asia/Seoul)
    static let now = date("2026-11-08T10:00:00+09:00")
    static let offline = APIError.network(.notConnectedToInternet)
    static let serverError = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")
    static let noReply = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "넣은 쪽이 없어요")

    static func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    static func source(
        highlightId: String? = "hl_1",
        text: String? = "작은 습관이 큰 차이를 만든다",
        page: Int? = 132,
        bookTitle: String = "아주 작은 습관의 힘",
        deleted: Bool = false
    ) -> ActionSource {
        ActionSource(highlightId: highlightId, text: text, page: page, bookTitle: bookTitle, deleted: deleted)
    }

    static func todo(
        _ id: String,
        content: String? = nil,
        savedAt: Date = date("2026-11-07T12:00:00+09:00"),
        sources: [ActionSource] = [source()]
    ) -> Action {
        Action(
            id: id, content: content ?? "해보기 \(id)", status: .todo, savedAt: savedAt, doneAt: nil, sources: sources)
    }

    static func done(
        _ id: String,
        content: String? = nil,
        savedAt: Date = date("2026-10-01T12:00:00+09:00"),
        doneAt: Date = date("2026-11-05T12:00:00+09:00"),
        sources: [ActionSource] = [source()]
    ) -> Action {
        Action(
            id: id, content: content ?? "해보기 \(id)", status: .done, savedAt: savedAt, doneAt: doneAt,
            sources: sources)
    }

    /// `act_<시작>`부터 `count`개의 해볼 것.
    static func todos(from start: Int, count: Int) -> [Action] {
        (start..<(start + count)).map { todo("act_\($0)") }
    }

    /// `done_<시작>`부터 `count`개의 해본 것.
    static func dones(from start: Int, count: Int) -> [Action] {
        (start..<(start + count)).map { done("done_\($0)") }
    }

    static func page(
        _ items: [Action], nextCursor: String? = nil, todo: Int, done: Int
    ) -> ActionPage {
        ActionPage(items: items, nextCursor: nextCursor, counts: ActionCounts(todo: todo, done: done))
    }
}

/// 가짜를 넘긴 해보기 목록 화면 모델 하나. 시계는 2026-11-08 10:00(Asia/Seoul)에 고정한다.
@MainActor
struct ActionListHarness {
    let model: ActionListModel
    let actionsAPI: FakeActionsAPI

    init(actionsAPI: FakeActionsAPI, bookId: String? = nil) {
        self.actionsAPI = actionsAPI
        let now = ActionListFixtures.now
        self.model = ActionListModel(
            actionsAPI: actionsAPI,
            bookId: bookId,
            now: { now },
            timeZone: ActionListFixtures.seoul
        )
    }

    /// `PATCH /actions/{id}`가 `count`번 가짜에 닿을 때까지 기다린다.
    func waitForUpdateCalls(_ count: Int) async {
        var tries = 0
        while actionsAPI.updateCalls.count < count, tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }
}
