import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct SignInTests {
    @Test(
        "AUTH-01 V7 가짜 Apple이 identityToken, authorizationCode를 줌 → 로그인 본문 token, authorizationCode가 그 값, nonce가 그 시도에서 만든 원래 값. Apple 요청의 nonce는 원래 값의 SHA-256 16진수. 대조군: 두 번 시도 → 두 원래 값이 다르다"
    )
    func sendsRawNonceAndHashesForApple() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = SignInHarness(defaults: storage.defaults)
        await harness.openToSignIn()
        try #require(harness.model.state == .signIn)

        try? await harness.model.signIn()

        let credentials = harness.authAPI.credentials
        try #require(credentials.count == 1)
        #expect(credentials[0].identityToken == "apple-identity-token-abc")
        #expect(credentials[0].authorizationCode == "apple-auth-code-xyz")
        let firstNonce = credentials[0].nonce
        #expect(!firstNonce.isEmpty)
        try #require(harness.apple.nonceHashes.count == 1)
        #expect(harness.apple.nonceHashes[0] == SignInFixtures.sha256Hex(firstNonce))
        #expect(harness.apple.nonceHashes[0] != firstNonce)

        // 대조군: 두 번째 시도는 새 원래 값
        await harness.model.logout()
        try? await harness.model.signIn()

        let again = harness.authAPI.credentials
        try #require(again.count == 2)
        try #require(harness.apple.nonceHashes.count == 2)
        #expect(again[1].nonce != firstNonce)
        #expect(harness.apple.nonceHashes[1] == SignInFixtures.sha256Hex(again[1].nonce))
    }

    @Test("AUTH-01 V8 로그인 200 뒤 GET /me의 agreements null → .agreement / 같은 버전 → .main")
    func routesByAgreementsAfterLogin() async throws {
        let cases: [(Agreements?, AppState)] = [
            (nil, .agreement),
            (LaunchFixtures.currentAgreements, .main),
        ]
        for (agreements, expected) in cases {
            let storage = TestDefaults()
            defer { storage.tearDown() }
            let harness = SignInHarness(
                meAPI: FakeMeAPI(.success(LaunchFixtures.me(agreements: agreements))),
                defaults: storage.defaults
            )
            await harness.openToSignIn()
            try #require(harness.model.state == .signIn)

            try? await harness.model.signIn()

            #expect(harness.authAPI.loginCallCount == 1)
            #expect(harness.meAPI.callCount == 1)
            #expect(harness.model.state == expected)
        }
    }

    @Test(
        "AUTH-01 V9 가짜 Apple이 취소 → .signIn, 오류 문구 없음, 로그인 호출 0번. 대조군: 로그인 401 PROVIDER_TOKEN_INVALID → .signIn, 오류 문구 \"로그인하지 못했어요. 다시 해 주세요\", 저장한 토큰 없음"
    )
    func cancelShowsNoErrorButRejectionDoes() async throws {
        // 취소
        let cancelStorage = TestDefaults()
        defer { cancelStorage.tearDown() }
        let canceled = SignInHarness(
            apple: FakeAppleAuthorizer(.failure(SignInFixtures.canceled)),
            defaults: cancelStorage.defaults
        )
        await canceled.openToSignIn()
        try #require(canceled.model.state == .signIn)
        let canceledScreen = SignInModel(appModel: canceled.model)

        await canceledScreen.signIn()

        #expect(canceled.model.state == .signIn)
        #expect(canceledScreen.errorMessage == nil)
        #expect(canceled.authAPI.loginCallCount == 0)

        // 대조군: 서버가 Apple 토큰을 거절
        let rejectStorage = TestDefaults()
        defer { rejectStorage.tearDown() }
        let rejected = SignInHarness(
            loginResults: [.failure(SignInFixtures.providerInvalid)],
            defaults: rejectStorage.defaults
        )
        await rejected.openToSignIn()
        try #require(rejected.model.state == .signIn)
        let rejectedScreen = SignInModel(appModel: rejected.model)

        await rejectedScreen.signIn()

        #expect(rejected.authAPI.loginCallCount == 1)
        #expect(rejected.model.state == .signIn)
        #expect(rejectedScreen.errorMessage == "로그인하지 못했어요. 다시 해 주세요")
        #expect(rejected.tokenStore.load() == nil)
    }

    @Test(
        "AUTH-01 V10 로그인이 도는 동안 로그인을 한 번 더, 로그아웃을 한 번 부름 → 로그인 호출 1번, 로그아웃 호출 0번. 대조군: 끝난 뒤 다시 로그인 → 호출 합 2번"
    )
    func ignoresCallsWhileLoginRuns() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        // 첫 로그인은 멈췄다가 거절된다(S01에 남아 다시 누를 수 있게)
        let harness = SignInHarness(
            holdFirstLogin: true,
            loginResults: [.failure(SignInFixtures.providerInvalid), .success(())],
            defaults: storage.defaults
        )
        await harness.openToSignIn()
        try #require(harness.model.state == .signIn)

        let first = Task { try? await harness.model.signIn() }
        await harness.waitForLoginInFlight()
        try #require(harness.authAPI.loginCallCount == 1)

        // 첫 로그인이 멈춰 있는 동안
        try? await harness.model.signIn()
        await harness.model.logout()

        #expect(harness.authAPI.loginCallCount == 1)
        #expect(harness.authAPI.logoutCallCount == 0)

        harness.authAPI.releaseLogin()
        await first.value
        try #require(harness.model.state == .signIn)

        // 대조군: 끝난 뒤 다시 로그인
        try? await harness.model.signIn()

        #expect(harness.authAPI.loginCallCount == 2)
    }
}
