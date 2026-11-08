import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 약관 확인 테스트가 쓰는 가짜와 도우미.

/// `POST /me/agreements` 가짜. 보낸 버전을 차례로 남기고, 넣은 결과를 차례로 돌려준다(하나 남으면 계속).
final class FakeAgreementAPI: AgreementAPI {
    private struct State {
        var results: [Result<Void, APIError>]
        var sent: [Agreements] = []
    }

    private let state: Mutex<State>

    init(_ results: Result<Void, APIError>...) {
        self.state = Mutex(State(results: results.isEmpty ? [.success(())] : results))
    }

    /// 보낸 두 버전, 보낸 순서대로.
    var sent: [Agreements] {
        state.withLock { $0.sent }
    }

    var callCount: Int {
        state.withLock { $0.sent.count }
    }

    func confirmAgreements(_ agreements: Agreements) async throws {
        let result = state.withLock { state in
            state.sent.append(agreements)
            return state.results.count > 1 ? state.results.removeFirst() : state.results[0]
        }
        try result.get()
    }
}

enum AgreementFixtures {
    /// 두 버전을 다르게 둬 서로 바뀌어 보내지 않는지 본다.
    static let current = Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02")
    static let changed = Agreements(termsVersion: "2026-12-01", privacyVersion: "2026-12-01")
    static let versionMismatch = APIError.server(
        status: 422,
        code: "VALIDATION_FAILED",
        message: "약관 버전이 지금 버전과 달라요"
    )
}

/// 약관 확인 가짜를 붙인 `AppModel` 하나. 로그인한 채로, `GET /me`의 agreements가 null인 사용자로 시작한다.
@MainActor
struct AgreementHarness {
    let model: AppModel
    let appConfigAPI: FakeAppConfigAPI
    let meAPI: FakeMeAPI
    let agreementAPI: FakeAgreementAPI
    let urlOpener: FakeURLOpener

    init(
        appConfigAPI: FakeAppConfigAPI = FakeAppConfigAPI(
            .success(LaunchFixtures.config(agreements: AgreementFixtures.current))
        ),
        agreementAPI: FakeAgreementAPI = FakeAgreementAPI(.success(())),
        defaults: UserDefaults
    ) {
        self.appConfigAPI = appConfigAPI
        self.meAPI = FakeMeAPI(.success(LaunchFixtures.me(agreements: nil)))
        self.agreementAPI = agreementAPI
        self.urlOpener = FakeURLOpener()
        self.model = AppModel(
            appVersion: "1.0.0",
            tokenStore: InMemoryTokenStore(tokens: LaunchFixtures.tokens),
            appConfigAPI: appConfigAPI,
            meAPI: meAPI,
            configStore: AppConfigStore(defaults: defaults),
            urlOpener: urlOpener,
            agreementAPI: agreementAPI
        )
    }

    /// 앱을 열어 약관 화면까지 가고, 그 화면 모델을 만든다.
    func openToAgreement() async -> AgreementModel {
        await model.start()
        return AgreementModel(appModel: model, urlOpener: urlOpener)
    }
}
