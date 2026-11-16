import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 시작 요청 제한 시간 테스트가 쓰는 가짜와 도우미.

/// 시작 요청 가짜가 부를 때마다 돌려줄 답 하나.
enum LaunchReply<Value: Sendable>: Sendable {
    /// 곧바로 이 결과를 돌려준다.
    case answer(Result<Value, APIError>)
    /// `release(_:)`를 부르거나 취소될 때까지 기다린다. 놓지 않으면 답하지 않는 서버다.
    case hold
}

/// 넣은 답을 차례로 돌려주고(하나 남으면 계속), 부른 수와 받은 취소 수를 센다.
///
/// - `.hold`인 부르기는 `release(_:)`가 놓을 때까지 멈춘다. 그사이 취소되면 `CancellationError`를 던지고 취소 수를 하나 센다.
/// - 이미 답한 부르기는 나중에 취소돼도 세지 않는다.
final class LaunchReplies<Value: Sendable>: Sendable {
    private struct Waiter {
        let id: Int
        let continuation: CheckedContinuation<Value, any Error>
    }

    private struct State {
        var replies: [LaunchReply<Value>]
        var callCount = 0
        var cancelCount = 0
        var nextID = 0
        var waiters: [Waiter] = []
        var cancelledIDs: Set<Int> = []
        var answeredIDs: Set<Int> = []
    }

    private let state: Mutex<State>

    init(_ replies: [LaunchReply<Value>]) {
        self.state = Mutex(State(replies: replies))
    }

    var callCount: Int {
        state.withLock { $0.callCount }
    }

    /// 멈춘 동안 받은 취소 수.
    var cancelCount: Int {
        state.withLock { $0.cancelCount }
    }

    /// 지금 멈춰 있는 부르기 수.
    var waitingCount: Int {
        state.withLock { $0.waiters.count }
    }

    /// 가장 먼저 멈춘 부르기에 `result`로 답한다. 멈춘 부르기가 없으면 false.
    @discardableResult
    func release(_ result: Result<Value, APIError>) -> Bool {
        let continuation: CheckedContinuation<Value, any Error>? = state.withLock { state in
            guard !state.waiters.isEmpty else { return nil }
            let waiter = state.waiters.removeFirst()
            state.answeredIDs.insert(waiter.id)
            return waiter.continuation
        }
        guard let continuation else { return false }
        continuation.resume(with: result)
        return true
    }

    func call() async throws -> Value {
        let (id, reply): (Int, LaunchReply<Value>) = state.withLock { state in
            state.callCount += 1
            state.nextID += 1
            let reply = state.replies.count > 1 ? state.replies.removeFirst() : state.replies[0]
            return (state.nextID, reply)
        }
        if case .answer(let result) = reply {
            return try result.get()
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Value, any Error>) in
                let cancelled: Bool = state.withLock { state in
                    if state.cancelledIDs.contains(id) { return true }
                    state.waiters.append(Waiter(id: id, continuation: continuation))
                    return false
                }
                if cancelled { continuation.resume(throwing: CancellationError()) }
            }
        } onCancel: {
            let continuation: CheckedContinuation<Value, any Error>? = state.withLock { state in
                guard !state.answeredIDs.contains(id), !state.cancelledIDs.contains(id) else { return nil }
                state.cancelCount += 1
                state.cancelledIDs.insert(id)
                if let index = state.waiters.firstIndex(where: { $0.id == id }) {
                    return state.waiters.remove(at: index).continuation
                }
                return nil
            }
            continuation?.resume(throwing: CancellationError())
        }
    }
}

/// `/app-config` 가짜. 답하지 않게(`.hold`) 둘 수 있다.
final class HeldAppConfigAPI: AppConfigAPI {
    let replies: LaunchReplies<AppConfig>

    init(_ replies: LaunchReply<AppConfig>...) {
        self.replies = LaunchReplies(replies)
    }

    var callCount: Int { replies.callCount }
    var cancelCount: Int { replies.cancelCount }
    var waitingCount: Int { replies.waitingCount }

    @discardableResult
    func release(_ result: Result<AppConfig, APIError>) -> Bool {
        replies.release(result)
    }

    func appConfig() async throws -> AppConfig {
        try await replies.call()
    }
}

/// `GET /me` 가짜. 답하지 않게(`.hold`) 둘 수 있다.
final class HeldMeAPI: MeAPI {
    let replies: LaunchReplies<Me>

    init(_ replies: LaunchReply<Me>...) {
        self.replies = LaunchReplies(replies)
    }

    var callCount: Int { replies.callCount }
    var cancelCount: Int { replies.cancelCount }
    var waitingCount: Int { replies.waitingCount }

    @discardableResult
    func release(_ result: Result<Me, APIError>) -> Bool {
        replies.release(result)
    }

    func me() async throws -> Me {
        try await replies.call()
    }
}

enum LaunchTimeoutFixtures {
    /// 기기에 둔 사용자 ID(지난번 `GET /me`에서 받은 값).
    static let storedUserID = "usr_stored_111"
    /// 이번 `GET /me`가 주는 사용자 ID.
    static let receivedUserID = "usr_received_222"
    static let oldAgreements = Agreements(termsVersion: "2026-09-01", privacyVersion: "2026-09-01")
}

/// 손으로 미는 시계를 시작 시계로 넘긴 `AppModel` 하나와 그 가짜들.
///
/// `start()`와 `signIn()`은 따로 띄우고(`beginStart()`, `beginSignIn()`), 끝났는지는 `startFinished`·`signInFinished`로 본다.
/// 답하지 않는 가짜를 기다리다 테스트가 멈추지 않게 하려는 것이다.
@MainActor
final class LaunchTimeoutHarness {
    let model: AppModel
    let clock: ManualClock
    let appConfigAPI: HeldAppConfigAPI
    let meAPI: HeldMeAPI
    let tokenStore: InMemoryTokenStore
    let configStore: AppConfigStore
    let authAPI: FakeAuthAPI
    private(set) var startFinished = false
    private(set) var signInFinished = false

    init(
        appVersion: String = "1.0.0",
        tokens: Tokens? = LaunchFixtures.tokens,
        appConfigAPI: HeldAppConfigAPI = HeldAppConfigAPI(.answer(.success(LaunchFixtures.config()))),
        meAPI: HeldMeAPI = HeldMeAPI(.answer(.success(LaunchFixtures.me()))),
        defaults: UserDefaults
    ) {
        let clock = ManualClock()
        let tokenStore = InMemoryTokenStore(tokens: tokens)
        let configStore = AppConfigStore(defaults: defaults)
        let authAPI = FakeAuthAPI(tokenStore: tokenStore)
        self.clock = clock
        self.appConfigAPI = appConfigAPI
        self.meAPI = meAPI
        self.tokenStore = tokenStore
        self.configStore = configStore
        self.authAPI = authAPI
        self.model = AppModel(
            appVersion: appVersion,
            tokenStore: tokenStore,
            appConfigAPI: appConfigAPI,
            meAPI: meAPI,
            configStore: configStore,
            urlOpener: FakeURLOpener(),
            authAPI: authAPI,
            appleSignIn: AppleSignIn(authorizer: FakeAppleAuthorizer(.success(SignInFixtures.authorization))),
            launchClock: clock
        )
    }

    /// 앱을 연다(`start()`). 끝나면 `startFinished`가 true.
    func beginStart() {
        startFinished = false
        Task {
            await model.start()
            startFinished = true
        }
    }

    /// S01 "Apple로 계속하기"(`signIn()`). 끝나면 `signInFinished`가 true.
    func beginSignIn() {
        signInFinished = false
        Task {
            try? await model.signIn()
            signInFinished = true
        }
    }
}
