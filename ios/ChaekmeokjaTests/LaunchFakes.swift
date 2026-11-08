import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 앱 시작 테스트가 쓰는 가짜와 도우미.

/// `/app-config` 가짜. 넣은 결과를 차례로 돌려주고, 하나 남으면 그것을 계속 돌려준다. 부른 수를 센다.
final class FakeAppConfigAPI: AppConfigAPI {
    private struct State {
        var results: [Result<AppConfig, APIError>]
        var callCount = 0
    }

    private let state: Mutex<State>

    init(_ results: Result<AppConfig, APIError>...) {
        self.state = Mutex(State(results: results))
    }

    var callCount: Int {
        state.withLock { $0.callCount }
    }

    func appConfig() async throws -> AppConfig {
        let result = state.withLock { state in
            state.callCount += 1
            return state.results.count > 1 ? state.results.removeFirst() : state.results[0]
        }
        return try result.get()
    }
}

/// `GET /me` 가짜. 넣은 결과를 차례로 돌려주고, 하나 남으면 그것을 계속 돌려준다. 부른 수를 센다.
final class FakeMeAPI: MeAPI {
    private struct State {
        var results: [Result<Me, APIError>]
        var callCount = 0
    }

    private let state: Mutex<State>

    init(_ results: Result<Me, APIError>...) {
        self.state = Mutex(State(results: results))
    }

    var callCount: Int {
        state.withLock { $0.callCount }
    }

    func me() async throws -> Me {
        let result = state.withLock { state in
            state.callCount += 1
            return state.results.count > 1 ? state.results.removeFirst() : state.results[0]
        }
        return try result.get()
    }
}

/// 바깥 주소 열기 가짜. 연 주소를 차례로 남긴다.
@MainActor
final class FakeURLOpener: URLOpening {
    private(set) var openedURLs: [URL] = []

    func open(_ url: URL) {
        openedURLs.append(url)
    }
}

/// 테스트마다 따로 쓰는 `UserDefaults` suite. 끝나면 `tearDown()`으로 지운다.
struct TestDefaults {
    let suiteName = "com.chaekmeokja.tests.appconfig.\(UUID().uuidString)"

    var defaults: UserDefaults {
        UserDefaults(suiteName: suiteName)!
    }

    func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
    }
}

enum LaunchFixtures {
    static let currentAgreements = Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-01")
    static let tokens = Tokens(accessToken: "access-launch-111", refreshToken: "refresh-launch-111")
    static let offline = APIError.network(.notConnectedToInternet)

    static func config(
        minSupportedVersion: String = "1.0.0",
        agreements: Agreements = currentAgreements,
        bookTitleMaxLength: Int = 100
    ) -> AppConfig {
        AppConfig(
            minSupportedVersion: minSupportedVersion,
            agreements: agreements,
            bookTitleMaxLength: bookTitleMaxLength,
            bookAuthorMaxLength: 100
        )
    }

    static func me(agreements: Agreements? = currentAgreements) -> Me {
        Me(agreements: agreements)
    }
}

/// `AppModel` 하나와 그 가짜들.
@MainActor
struct LaunchHarness {
    let model: AppModel
    let appConfigAPI: FakeAppConfigAPI
    let meAPI: FakeMeAPI
    let tokenStore: InMemoryTokenStore
    let configStore: AppConfigStore
    let urlOpener: FakeURLOpener

    init(
        appVersion: String = "1.0.0",
        tokens: Tokens? = LaunchFixtures.tokens,
        appConfigAPI: FakeAppConfigAPI = FakeAppConfigAPI(.success(LaunchFixtures.config())),
        meAPI: FakeMeAPI = FakeMeAPI(.success(LaunchFixtures.me())),
        defaults: UserDefaults
    ) {
        self.appConfigAPI = appConfigAPI
        self.meAPI = meAPI
        self.tokenStore = InMemoryTokenStore(tokens: tokens)
        self.configStore = AppConfigStore(defaults: defaults)
        self.urlOpener = FakeURLOpener()
        self.model = AppModel(
            appVersion: appVersion,
            tokenStore: tokenStore,
            appConfigAPI: appConfigAPI,
            meAPI: meAPI,
            configStore: configStore,
            urlOpener: urlOpener
        )
    }
}
