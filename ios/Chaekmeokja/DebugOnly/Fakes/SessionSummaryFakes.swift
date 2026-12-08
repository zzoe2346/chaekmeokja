import APIClient
import Foundation
import Synchronization

/// 세션 요약(S11)과 세션 화면 테스트가 쓰는 가짜와 도우미.

/// 응답 전에 멈춰 두는 문. `open()` 전에 기다리기 시작한 호출은 열릴 때 함께 풀린다. 연 뒤에 온 호출은 바로 지나간다.
final class ReplyGate: Sendable {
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
struct FakeReply<Value: Sendable>: Sendable {
    let result: Result<Value, APIError>
    let gate: ReplyGate?

    static func success(_ value: Value, gate: ReplyGate? = nil) -> FakeReply {
        FakeReply(result: .success(value), gate: gate)
    }

    static func failure(_ error: APIError, gate: ReplyGate? = nil) -> FakeReply {
        FakeReply(result: .failure(error), gate: gate)
    }
}

/// 넣은 응답을 호출 순서대로 꺼낸다. 다 쓰면 마지막에 돌려준 결과를 문 없이 계속 돌려준다(처음부터 비었으면 500).
struct FakeReplyQueue<Value: Sendable>: Sendable {
    private static var missing: APIError {
        .server(status: 500, code: "INTERNAL", message: "넣은 결과가 없어요")
    }

    private var replies: [FakeReply<Value>]
    private var last: Result<Value, APIError>?

    init(_ replies: [FakeReply<Value>]) {
        self.replies = replies
    }

    mutating func append(_ more: [FakeReply<Value>]) {
        replies.append(contentsOf: more)
    }

    mutating func next() -> FakeReply<Value> {
        if !replies.isEmpty {
            let reply = replies.removeFirst()
            last = reply.result
            return reply
        }
        return FakeReply(result: last ?? .failure(Self.missing), gate: nil)
    }
}

/// `GET /sessions/{id}/summary` 가짜.
final class FakeSessionSummaryAPI: SessionSummaryAPI, Sendable {
    private struct State {
        var replies: FakeReplyQueue<SessionSummary>
        var calls: [String] = []
    }

    private let state: Mutex<State>

    init(_ replies: FakeReply<SessionSummary>...) {
        self.state = Mutex(State(replies: FakeReplyQueue(replies)))
    }

    /// 받은 sessionId, 받은 순서대로.
    var calls: [String] {
        state.withLock { $0.calls }
    }

    func script(_ replies: FakeReply<SessionSummary>...) {
        state.withLock { $0.replies.append(replies) }
    }

    func summary(sessionId: String) async throws -> SessionSummary {
        let reply = state.withLock { state -> FakeReply<SessionSummary> in
            state.calls.append(sessionId)
            return state.replies.next()
        }
        await reply.gate?.wait()
        return try reply.result.get()
    }
}

/// `onRoute`로 나간 경로.
@MainActor
final class SessionRouteRecorder {
    private(set) var routes: [SessionRoute] = []

    func record(_ route: SessionRoute) {
        routes.append(route)
    }
}

/// `onClose`로 받은 서재 문구. 닫힐 때마다 하나(문구 없으면 nil).
@MainActor
final class SessionCloseRecorder {
    private(set) var notices: [String?] = []

    func record(_ notice: String?) {
        notices.append(notice)
    }
}

enum SessionSummaryFixtures {
    static let sessionId = "se_1"
    static let notFoundNotice = "독서를 찾지 못했어요"

    static let invalidState = APIError.server(status: 409, code: "INVALID_STATE", message: "")
    static let validation = APIError.server(status: 422, code: "VALIDATION_FAILED", message: "")
    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "")
    static let serverError = APIError.server(status: 500, code: "INTERNAL", message: "잠시 뒤에 다시 해 주세요")
    static let offline = APIError.network(.notConnectedToInternet)

    static func summary(
        readSeconds: Int = 3480,
        photoCount: Int = 4,
        savedCount: Int = 3,
        askNotification: Bool = false
    ) -> SessionSummary {
        SessionSummary(
            readSeconds: readSeconds,
            photoCount: photoCount,
            savedCount: savedCount,
            askNotification: askNotification
        )
    }

    static func config() -> AppConfig {
        AppConfig(
            minSupportedVersion: "1.0.0",
            agreements: LaunchFixtures.currentAgreements,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100
        )
    }
}

enum AsyncWaiting {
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
