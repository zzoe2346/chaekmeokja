import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct LaunchSessionTests {
    @Test(
        "AUTH-02 V6 토큰 저장됨, GET /me의 agreements가 /app-config와 같음 → .main, GET /me 1번, 로그인 0번. 대조군: 토큰 없음 → .signIn, GET /me 0번"
    )
    func savedTokenGoesToMain() async {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let signedIn = LaunchHarness(defaults: storage.defaults)

        await signedIn.model.start()

        #expect(signedIn.model.state == .main)
        #expect(signedIn.meAPI.callCount == 1)
        // 로그인 0번: S01을 거치지 않았고 저장한 토큰이 그대로다
        #expect(signedIn.tokenStore.load() == LaunchFixtures.tokens)

        // 대조군: 토큰 없음
        let noTokenStorage = TestDefaults()
        defer { noTokenStorage.tearDown() }
        let signedOut = LaunchHarness(tokens: nil, defaults: noTokenStorage.defaults)

        await signedOut.model.start()

        #expect(signedOut.model.state == .signIn)
        #expect(signedOut.meAPI.callCount == 0)
    }

    @Test(
        "AUTH-04 V11 토큰 저장됨, GET /me의 termsVersion이 /app-config와 다름 → .agreement / privacyVersion만 다름 → .agreement / 둘 다 같음 → .main"
    )
    func agreementVersionMismatchShowsAgreement() async {
        let cases: [(Agreements, AppState)] = [
            (Agreements(termsVersion: "2026-09-01", privacyVersion: "2026-10-01"), .agreement),
            (Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-09-01"), .agreement),
            (Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-01"), .main),
        ]
        for (meAgreements, expected) in cases {
            let storage = TestDefaults()
            defer { storage.tearDown() }
            let harness = LaunchHarness(
                appConfigAPI: FakeAppConfigAPI(
                    .success(
                        LaunchFixtures.config(
                            agreements: Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-01")))),
                meAPI: FakeMeAPI(.success(LaunchFixtures.me(agreements: meAgreements))),
                defaults: storage.defaults
            )

            await harness.model.start()

            #expect(harness.model.state == expected)
        }
    }

    @Test(
        "AUTH-02 V16 토큰 저장됨, GET /me 연결 실패, 둔 agreements가 지금 버전과 같음 → .main / 둔 값 없음 → .launchFailed / 둔 값이 옛 버전 → .launchFailed"
    )
    func offlineMeUsesConfirmedAgreements() async {
        let current = Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-01")
        let old = Agreements(termsVersion: "2026-09-01", privacyVersion: "2026-09-01")
        let cases: [(Agreements?, AppState)] = [
            (current, .main),
            (nil, .launchFailed),
            (old, .launchFailed),
        ]
        for (confirmed, expected) in cases {
            let storage = TestDefaults()
            defer { storage.tearDown() }
            if let confirmed {
                AppConfigStore(defaults: storage.defaults).saveConfirmedAgreements(confirmed)
            }
            let harness = LaunchHarness(
                appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config(agreements: current))),
                meAPI: FakeMeAPI(.failure(LaunchFixtures.offline)),
                defaults: storage.defaults
            )

            await harness.model.start()

            #expect(harness.model.state == expected)
        }
    }

    @Test("AUTH-02 V17 토큰 저장됨, GET /me가 APIError.loggedOut → .signIn")
    func loggedOutMeGoesToSignIn() async {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = LaunchHarness(
            meAPI: FakeMeAPI(.failure(.loggedOut)),
            defaults: storage.defaults
        )

        await harness.model.start()

        #expect(harness.model.state == .signIn)
    }
}
