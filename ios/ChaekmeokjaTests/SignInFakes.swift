import APIClient
import AuthenticationServices
import CryptoKit
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 로그인 테스트가 쓰는 가짜와 도우미.

/// Apple 로그인 창 가짜. 요청에 넣은 nonce 해시를 차례로 남기고, 넣은 결과를 차례로 돌려준다(하나 남으면 계속).
final class FakeAppleAuthorizer: AppleAuthorizing, Sendable {
    private struct State {
        var results: [Result<AppleAuthorization, any Error>]
        var nonceHashes: [String] = []
    }

    private let state: Mutex<State>

    init(_ results: Result<AppleAuthorization, any Error>...) {
        self.state = Mutex(State(results: results))
    }

    /// Apple 요청에 들어간 nonce 값, 받은 순서대로.
    var nonceHashes: [String] {
        state.withLock { $0.nonceHashes }
    }

    func authorize(nonceHash: String) async throws -> AppleAuthorization {
        let result = state.withLock { state in
            state.nonceHashes.append(nonceHash)
            return state.results.count > 1 ? state.results.removeFirst() : state.results[0]
        }
        return try result.get()
    }
}

/// 로그인·로그아웃 가짜. 받은 자격 증명을 남기고 부른 수를 센다.
///
/// - 로그인이 성공하면 `APIService`처럼 토큰 저장소에 토큰을 둔다.
/// - `holdFirstLogin`이면 첫 로그인은 `releaseLogin()`을 부를 때까지 끝나지 않는다.
final class FakeAuthAPI: AuthAPI, Sendable {
    private struct State {
        var loginResults: [Result<Void, APIError>]
        var credentials: [AppleCredential] = []
        var logoutCallCount = 0
        var held: CheckedContinuation<Void, Never>?
    }

    private let state: Mutex<State>
    private let tokenStore: any TokenStore
    private let holdFirstLogin: Bool

    init(
        tokenStore: any TokenStore,
        holdFirstLogin: Bool = false,
        loginResults: [Result<Void, APIError>] = [.success(())]
    ) {
        self.tokenStore = tokenStore
        self.holdFirstLogin = holdFirstLogin
        self.state = Mutex(State(loginResults: loginResults.isEmpty ? [.success(())] : loginResults))
    }

    var loginCallCount: Int {
        state.withLock { $0.credentials.count }
    }

    var logoutCallCount: Int {
        state.withLock { $0.logoutCallCount }
    }

    /// 서버로 보낸 자격 증명, 받은 순서대로.
    var credentials: [AppleCredential] {
        state.withLock { $0.credentials }
    }

    /// 멈춰 둔 첫 로그인을 끝낸다.
    func releaseLogin() {
        let held = state.withLock { state in
            let held = state.held
            state.held = nil
            return held
        }
        held?.resume()
    }

    func login(apple credential: AppleCredential) async throws {
        if holdFirstLogin {
            let isFirst = state.withLock { $0.credentials.isEmpty }
            if isFirst {
                await withCheckedContinuation { continuation in
                    state.withLock { state in
                        state.credentials.append(credential)
                        state.held = continuation
                    }
                }
                try finishLogin(popResult())
                return
            }
        }
        state.withLock { $0.credentials.append(credential) }
        try finishLogin(popResult())
    }

    func logout() async {
        state.withLock { $0.logoutCallCount += 1 }
        tokenStore.clear()
    }

    private func popResult() -> Result<Void, APIError> {
        state.withLock { state in
            state.loginResults.count > 1 ? state.loginResults.removeFirst() : state.loginResults[0]
        }
    }

    private func finishLogin(_ result: Result<Void, APIError>) throws {
        try result.get()
        tokenStore.save(SignInFixtures.tokens)
    }
}

enum SignInFixtures {
    static let tokens = Tokens(accessToken: "access-signin-111", refreshToken: "refresh-signin-111")
    static let authorization = AppleAuthorization(
        identityToken: "apple-identity-token-abc",
        authorizationCode: "apple-auth-code-xyz"
    )
    static let providerInvalid = APIError.server(
        status: 401,
        code: "PROVIDER_TOKEN_INVALID",
        message: "Apple 로그인을 다시 해 주세요"
    )
    static let canceled = ASAuthorizationError(.canceled)

    /// 원래 nonce의 SHA-256 소문자 16진수(서버 `AppleTokenVerifier`와 같은 셈).
    static func sha256Hex(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// 로그인 가짜를 붙인 `AppModel` 하나. 토큰 없이 시작한다.
@MainActor
struct SignInHarness {
    let model: AppModel
    let apple: FakeAppleAuthorizer
    let authAPI: FakeAuthAPI
    let meAPI: FakeMeAPI
    let tokenStore: InMemoryTokenStore

    init(
        apple: FakeAppleAuthorizer = FakeAppleAuthorizer(.success(SignInFixtures.authorization)),
        holdFirstLogin: Bool = false,
        loginResults: [Result<Void, APIError>] = [.success(())],
        meAPI: FakeMeAPI = FakeMeAPI(.success(LaunchFixtures.me())),
        defaults: UserDefaults
    ) {
        let tokenStore = InMemoryTokenStore()
        self.tokenStore = tokenStore
        self.apple = apple
        self.meAPI = meAPI
        let authAPI = FakeAuthAPI(
            tokenStore: tokenStore,
            holdFirstLogin: holdFirstLogin,
            loginResults: loginResults
        )
        self.authAPI = authAPI
        self.model = AppModel(
            appVersion: "1.0.0",
            tokenStore: tokenStore,
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config())),
            meAPI: meAPI,
            configStore: AppConfigStore(defaults: defaults),
            urlOpener: FakeURLOpener(),
            authAPI: authAPI,
            appleSignIn: AppleSignIn(authorizer: apple)
        )
    }

    /// 앱을 열어 S01까지 간다.
    func openToSignIn() async {
        await model.start()
    }

    /// 첫 로그인이 서버 호출에 닿을 때까지 기다린다.
    func waitForLoginInFlight() async {
        var tries = 0
        while authAPI.loginCallCount == 0, tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }
}
