import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 온보딩(게스트 시작, 예시 책) 테스트가 쓰는 가짜와 도우미.

/// 게스트 시작 가짜. `loginAsGuest`가 `APIService`처럼 토큰 저장소에 토큰을 둔다.
/// `link`는 받은 게스트 ID를 적어 두고 `switchesAccount`를 돌려준다(true면 이미 있던 Apple 계정으로 바뀜).
final class GuestFakeAuthAPI: AuthAPI, Sendable {
    private let tokenStore: any TokenStore
    private let guestCalls = Mutex(0)
    private let linkedGuests = Mutex<[String]>([])
    private let switchesAccount: Bool

    init(tokenStore: any TokenStore, switchesAccount: Bool = false) {
        self.tokenStore = tokenStore
        self.switchesAccount = switchesAccount
    }

    var guestCallCount: Int { guestCalls.withLock { $0 } }
    /// `link`가 받은 게스트 ID, 부른 순서대로.
    var linkedGuestIDs: [String] { linkedGuests.withLock { $0 } }

    func link(apple credential: AppleCredential, guestUserID: String) async throws -> Bool {
        linkedGuests.withLock { $0.append(guestUserID) }
        tokenStore.save(OnboardingFixtures.linkedTokens)
        return switchesAccount
    }

    /// `APIService`처럼 받은 토큰을 저장한다(Apple로 바로 로그인).
    func login(apple credential: AppleCredential) async throws {
        tokenStore.save(OnboardingFixtures.linkedTokens)
    }

    func loginAsGuest() async throws {
        guestCalls.withLock { $0 += 1 }
        tokenStore.save(OnboardingFixtures.tokens)
    }

    func logout() async {}
}

/// `POST /onboarding/sample-book` 가짜. 늘 같은 예시 책을 돌려준다.
final class FakeOnboardingAPI: OnboardingAPI {
    func sampleBook() async throws -> SampleBook {
        OnboardingFixtures.sample
    }
}

enum OnboardingFixtures {
    static let tokens = Tokens(accessToken: "fake-guest-access", refreshToken: "fake-guest-refresh")
    static let linkedTokens = Tokens(accessToken: "fake-apple-access", refreshToken: "fake-apple-refresh")
    static let sample = SampleBook(bookId: "bk_sample", sessionId: "ss_sample", photoId: "ph_sample")

    static func me(guest: Bool) -> Me {
        Me(id: "us_onboarding", agreements: nil, providers: guest ? [] : ["apple"])
    }

    /// 테스트마다 따로 쓰는 기기 저장소.
    static func defaults() -> UserDefaults {
        let name = "OnboardingTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }
}

/// 온보딩 가짜를 붙인 `AppModel` 하나.
@MainActor
struct OnboardingHarness {
    let model: AppModel
    let authAPI: GuestFakeAuthAPI
    let store: OnboardingStore
    let agreementAPI: FakeAgreementAPI

    /// - Parameter signedIn: 토큰을 넣고 시작(앱을 다시 연 경우). 아니면 첫 화면에서 시작.
    init(
        signedIn: Bool,
        guest: Bool = true,
        defaults: UserDefaults = OnboardingFixtures.defaults(),
        apple: FakeAppleAuthorizer = FakeAppleAuthorizer(.success(SignInFixtures.authorization)),
        switchesAccount: Bool = false,
        agreementAPI: FakeAgreementAPI = FakeAgreementAPI(.success(())),
        me: Me? = nil
    ) {
        let tokenStore = InMemoryTokenStore(tokens: signedIn ? OnboardingFixtures.tokens : nil)
        self.authAPI = GuestFakeAuthAPI(tokenStore: tokenStore, switchesAccount: switchesAccount)
        self.store = OnboardingStore(defaults: defaults)
        self.agreementAPI = agreementAPI
        self.model = AppModel(
            appVersion: "1.0.0",
            tokenStore: tokenStore,
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config())),
            meAPI: FakeMeAPI(.success(me ?? OnboardingFixtures.me(guest: guest))),
            configStore: AppConfigStore(defaults: defaults),
            urlOpener: FakeURLOpener(),
            agreementAPI: agreementAPI,
            authAPI: authAPI,
            appleSignIn: AppleSignIn(authorizer: apple),
            onboardingAPI: FakeOnboardingAPI(),
            onboardingStore: store
        )
    }
}
