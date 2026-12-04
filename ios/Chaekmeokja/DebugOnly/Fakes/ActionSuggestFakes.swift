import APIClient
import Foundation
import Synchronization

/// 해보기 제안(S10) 테스트가 쓰는 가짜와 도우미.

/// 응답 전에 멈춰 두는 문. `open()` 전에 기다리기 시작한 호출은 열릴 때 함께 풀린다. 연 뒤에 온 호출은 바로 지나간다.
final class ActionGate: Sendable {
    private struct State {
        var opened = false
        var arrived = 0
        var waiters: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())

    /// 문 앞에 닿은 호출 수(열린 뒤에 지나간 것도 센다).
    var arrivedCount: Int {
        state.withLock { $0.arrived }
    }

    func wait() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let passes = state.withLock { state -> Bool in
                state.arrived += 1
                if state.opened {
                    return true
                }
                state.waiters.append(continuation)
                return false
            }
            if passes {
                continuation.resume()
            }
        }
    }

    func open() {
        let waiters = state.withLock { state -> [CheckedContinuation<Void, Never>] in
            state.opened = true
            let waiters = state.waiters
            state.waiters = []
            return waiters
        }
        for waiter in waiters {
            waiter.resume()
        }
    }
}

/// 넣은 응답 하나. `gate`가 있으면 그 문이 열릴 때까지 돌려주지 않는다.
struct ActionReply<Value: Sendable>: Sendable {
    let result: Result<Value, APIError>
    let gate: ActionGate?

    static func success(_ value: Value, gate: ActionGate? = nil) -> ActionReply {
        ActionReply(result: .success(value), gate: gate)
    }

    static func failure(_ error: APIError, gate: ActionGate? = nil) -> ActionReply {
        ActionReply(result: .failure(error), gate: gate)
    }
}

/// 넣은 응답을 호출 순서대로 꺼낸다. 다 쓰면 마지막에 돌려준 결과를 문 없이 계속 돌려준다(처음부터 비었으면 500).
struct ActionReplyQueue<Value: Sendable>: Sendable {
    private static var missing: APIError {
        .server(status: 500, code: "INTERNAL", message: "넣은 결과가 없어요")
    }

    private var replies: [ActionReply<Value>]
    private var last: Result<Value, APIError>?

    init(_ replies: [ActionReply<Value>]) {
        self.replies = replies
    }

    mutating func append(_ more: [ActionReply<Value>]) {
        replies.append(contentsOf: more)
    }

    mutating func next() -> ActionReply<Value> {
        if !replies.isEmpty {
            let reply = replies.removeFirst()
            last = reply.result
            return reply
        }
        return ActionReply(result: last ?? .failure(Self.missing), gate: nil)
    }
}

/// `regenerate(sessionId:keepIds:)` 한 번의 입력.
struct ActionRegenerateCall: Sendable, Equatable {
    let sessionId: String
    let keepIds: [String]
}

/// `finish(sessionId:accept:idempotencyKey:)` 한 번의 입력.
struct ActionFinishCall: Sendable, Equatable {
    let sessionId: String
    let accept: [ActionAccept]
    let idempotencyKey: String
}

/// 해보기 제안 API 가짜. 메서드마다 응답을 줄 세우고 받은 호출을 남긴다.
final class FakeActionSuggestionAPI: ActionSuggestionAPI, Sendable {
    private struct State {
        var suggestions: ActionReplyQueue<ActionSuggestions>
        var regenerate: ActionReplyQueue<ActionSuggestions>
        var finish: ActionReplyQueue<[SessionSummaryAction]>
        var suggestionsCalls: [String] = []
        var regenerateCalls: [ActionRegenerateCall] = []
        var finishCalls: [ActionFinishCall] = []
    }

    private let state: Mutex<State>

    init(
        suggestions: [ActionReply<ActionSuggestions>],
        regenerate: [ActionReply<ActionSuggestions>] = [],
        finish: [ActionReply<[SessionSummaryAction]>] = []
    ) {
        self.state = Mutex(
            State(
                suggestions: ActionReplyQueue(suggestions),
                regenerate: ActionReplyQueue(regenerate),
                finish: ActionReplyQueue(finish)
            ))
    }

    /// `POST /sessions/{id}/action-suggestions`가 받은 sessionId, 받은 순서대로.
    var suggestionsCalls: [String] {
        state.withLock { $0.suggestionsCalls }
    }

    var regenerateCalls: [ActionRegenerateCall] {
        state.withLock { $0.regenerateCalls }
    }

    var finishCalls: [ActionFinishCall] {
        state.withLock { $0.finishCalls }
    }

    func scriptSuggestions(_ replies: ActionReply<ActionSuggestions>...) {
        state.withLock { $0.suggestions.append(replies) }
    }

    func scriptRegenerate(_ replies: ActionReply<ActionSuggestions>...) {
        state.withLock { $0.regenerate.append(replies) }
    }

    func scriptFinish(_ replies: ActionReply<[SessionSummaryAction]>...) {
        state.withLock { $0.finish.append(replies) }
    }

    func suggestions(sessionId: String) async throws -> ActionSuggestions {
        let reply = state.withLock { state -> ActionReply<ActionSuggestions> in
            state.suggestionsCalls.append(sessionId)
            return state.suggestions.next()
        }
        await reply.gate?.wait()
        return try reply.result.get()
    }

    func regenerate(sessionId: String, keepIds: [String]) async throws -> ActionSuggestions {
        let reply = state.withLock { state -> ActionReply<ActionSuggestions> in
            state.regenerateCalls.append(ActionRegenerateCall(sessionId: sessionId, keepIds: keepIds))
            return state.regenerate.next()
        }
        await reply.gate?.wait()
        return try reply.result.get()
    }

    func finish(sessionId: String, accept: [ActionAccept], idempotencyKey: String) async throws
        -> [SessionSummaryAction]
    {
        let reply = state.withLock { state -> ActionReply<[SessionSummaryAction]> in
            state.finishCalls.append(
                ActionFinishCall(sessionId: sessionId, accept: accept, idempotencyKey: idempotencyKey))
            return state.finish.next()
        }
        await reply.gate?.wait()
        return try reply.result.get()
    }
}

/// `GET /sessions/{id}/summary` 가짜.
final class FakeSessionSummaryAPI: SessionSummaryAPI, Sendable {
    private struct State {
        var replies: ActionReplyQueue<SessionSummary>
        var calls: [String] = []
    }

    private let state: Mutex<State>

    init(_ replies: ActionReply<SessionSummary>...) {
        self.state = Mutex(State(replies: ActionReplyQueue(replies)))
    }

    /// 받은 sessionId, 받은 순서대로.
    var calls: [String] {
        state.withLock { $0.calls }
    }

    func script(_ replies: ActionReply<SessionSummary>...) {
        state.withLock { $0.replies.append(replies) }
    }

    func summary(sessionId: String) async throws -> SessionSummary {
        let reply = state.withLock { state -> ActionReply<SessionSummary> in
            state.calls.append(sessionId)
            return state.replies.next()
        }
        await reply.gate?.wait()
        return try reply.result.get()
    }
}

/// `onRoute`로 나간 경로.
@MainActor
final class ActionRouteRecorder {
    private(set) var routes: [SessionRoute] = []

    func record(_ route: SessionRoute) {
        routes.append(route)
    }
}

/// `onClose`로 받은 서재 문구. 닫힐 때마다 하나(문구 없으면 nil).
@MainActor
final class ActionCloseRecorder {
    private(set) var notices: [String?] = []

    func record(_ notice: String?) {
        notices.append(notice)
    }
}

enum ActionSuggestFixtures {
    static let sessionId = "se_1"
    static let notFoundNotice = "독서를 찾지 못했어요"

    static let noHighlights = APIError.server(status: 409, code: "NO_HIGHLIGHTS", message: "")
    static let invalidState = APIError.server(status: 409, code: "INVALID_STATE", message: "")
    static let inProgress = APIError.server(status: 409, code: "SUGGESTION_IN_PROGRESS", message: "")
    static let regenerateLimit = APIError.server(status: 409, code: "REGENERATE_LIMIT", message: "")
    static let validation = APIError.server(status: 422, code: "VALIDATION_FAILED", message: "")
    static let unavailable = APIError.server(status: 503, code: "ACTION_UNAVAILABLE", message: "")
    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "")
    static let serverError = APIError.server(status: 500, code: "INTERNAL", message: "잠시 뒤에 다시 해 주세요")
    static let offline = APIError.network(.notConnectedToInternet)

    /// slot 번호의 근거 문장 글.
    static func sourceText(slot: Int) -> String {
        "근거 문장 \(slot)"
    }

    /// slot 번호의 제안. id는 `sg_<slot>`, 문구는 `<prefix> <slot>`, 근거 문장 하나.
    static func suggestion(slot: Int, prefix: String = "해보기") -> ActionSuggestion {
        ActionSuggestion(
            suggestionId: "sg_\(slot)",
            content: "\(prefix) \(slot)",
            sources: [
                ActionSuggestionSource(
                    highlightId: "hl_\(slot)",
                    text: sourceText(slot: slot),
                    bookTitle: "[책 제목]",
                    page: 10 + slot
                )
            ]
        )
    }

    /// `proposed` 응답. 제안은 slot 순.
    static func proposed(slots: [Int] = [1, 2, 3], prefix: String = "해보기", regenerationsLeft: Int = 2)
        -> ActionSuggestions
    {
        ActionSuggestions(
            status: .proposed,
            suggestions: slots.map { suggestion(slot: $0, prefix: prefix) },
            regenerationsLeft: regenerationsLeft
        )
    }

    static let finished = ActionSuggestions(status: .finished, suggestions: [], regenerationsLeft: 0)

    static func savedAction(_ index: Int, content: String? = nil) -> SessionSummaryAction {
        SessionSummaryAction(id: "ac_\(index)", content: content ?? "저장한 해보기 \(index)")
    }

    static func summary(
        readSeconds: Int = 3480,
        photoCount: Int = 4,
        savedCount: Int = 3,
        actions: [SessionSummaryAction] = [],
        askNotification: Bool = false
    ) -> SessionSummary {
        SessionSummary(
            readSeconds: readSeconds,
            photoCount: photoCount,
            savedCount: savedCount,
            actions: actions,
            askNotification: askNotification
        )
    }

    static func config(actionContentMaxLength: Int? = 200) -> AppConfig {
        AppConfig(
            minSupportedVersion: "1.0.0",
            agreements: LaunchFixtures.currentAgreements,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            actionContentMaxLength: actionContentMaxLength
        )
    }
}

/// `ActionSuggestModel` 하나와 그 가짜. 경로는 `routes`, 닫기는 `closes`에 남는다.
@MainActor
struct ActionSuggestHarness {
    let model: ActionSuggestModel
    let suggestionAPI: FakeActionSuggestionAPI
    let summaryAPI: FakeSessionSummaryAPI
    let routes: ActionRouteRecorder
    let closes: ActionCloseRecorder

    init(
        suggestionAPI: FakeActionSuggestionAPI,
        summaryAPI: FakeSessionSummaryAPI = FakeSessionSummaryAPI(.success(ActionSuggestFixtures.summary())),
        sessionId: String = ActionSuggestFixtures.sessionId,
        config: AppConfig? = ActionSuggestFixtures.config(),
        asksFirst: Bool = false
    ) {
        let routes = ActionRouteRecorder()
        let closes = ActionCloseRecorder()
        self.suggestionAPI = suggestionAPI
        self.summaryAPI = summaryAPI
        self.routes = routes
        self.closes = closes
        self.model = ActionSuggestModel(
            sessionId: sessionId,
            suggestionAPI: suggestionAPI,
            summaryAPI: summaryAPI,
            onRoute: { route in routes.record(route) },
            onClose: { notice in closes.record(notice) },
            config: { config },
            asksFirst: asksFirst
        )
    }

    /// 첫 응답 하나로 화면을 띄운다.
    static func loaded(
        _ first: ActionReply<ActionSuggestions>,
        summary: ActionReply<SessionSummary> = .success(ActionSuggestFixtures.summary())
    ) async -> ActionSuggestHarness {
        let harness = ActionSuggestHarness(
            suggestionAPI: FakeActionSuggestionAPI(suggestions: [first]),
            summaryAPI: FakeSessionSummaryAPI(summary)
        )
        await harness.model.onAppear()
        return harness
    }
}

enum ActionSuggestWaiting {
    /// `condition`이 참이 될 때까지 기다린다(넉넉히 양보한 뒤 그만둔다).
    @MainActor
    static func until(_ condition: () -> Bool) async {
        var tries = 0
        while !condition(), tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }

    /// 뒤에서 도는 일이 끝나도록 양보하고 잠깐 기다린다. "저절로 다시 부르지 않음"을 볼 때 쓴다.
    @MainActor
    static func settle(milliseconds: Int = 300) async {
        for _ in 0..<200 {
            await Task.yield()
        }
        try? await Task.sleep(for: .milliseconds(milliseconds))
        for _ in 0..<200 {
            await Task.yield()
        }
    }
}
