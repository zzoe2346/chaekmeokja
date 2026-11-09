import APIClient
import Foundation

@testable import Chaekmeokja

/// 설정 화면(S17) 테스트가 쓰는 값과 도우미.
enum SettingsScreenFixtures {
    static let offline = APIError.network(.notConnectedToInternet)

    static func me(
        providers: [String] = ["apple"],
        emailMasked: String? = "ab***@icloud.com",
        reviewEnabled: Bool = true,
        reviewTime: String = "21:00",
        hidePreview: Bool = false
    ) -> Me {
        Me(
            id: "usr_settings_1",
            agreements: LaunchFixtures.currentAgreements,
            providers: providers,
            emailMasked: emailMasked,
            settings: UserSettings(reviewEnabled: reviewEnabled, reviewTime: reviewTime, hidePreview: hidePreview)
        )
    }
}

/// `SettingsModel` 하나와 그 가짜들.
@MainActor
struct SettingsScreenHarness {
    let model: SettingsModel
    let meAPI: FakeMeAPI
    let urlOpener: FakeURLOpener

    init(meAPI: FakeMeAPI) {
        self.meAPI = meAPI
        self.urlOpener = FakeURLOpener()
        self.model = SettingsModel(meAPI: meAPI, urlOpener: urlOpener)
    }

    /// `GET /me`가 한 결과를 주는 화면을 만들고 불러온다.
    static func loaded(_ me: Me) async -> SettingsScreenHarness {
        let harness = SettingsScreenHarness(meAPI: FakeMeAPI(.success(me)))
        await harness.model.load()
        return harness
    }
}
