import APIClient
import Foundation

@testable import Chaekmeokja

/// 알림 시간 휠(SET-01) 테스트가 쓰는 도우미.

/// `SettingsModel` 하나와 그 가짜들(시간 고르기용).
@MainActor
struct SettingsTimePickerHarness {
    let model: SettingsModel
    let meAPI: FakeMeAPI
    let settingsAPI: FakeSettingsAPI
    let urlOpener: FakeURLOpener

    init(me: Me, settingsAPI: FakeSettingsAPI, reviewTimeStepMinutes: Int?) {
        self.meAPI = FakeMeAPI(.success(me))
        self.settingsAPI = settingsAPI
        self.urlOpener = FakeURLOpener()
        self.model = SettingsModel(
            meAPI: meAPI,
            urlOpener: urlOpener,
            settingsAPI: settingsAPI,
            reviewTimeStepMinutes: reviewTimeStepMinutes
        )
    }

    /// 지금 알림 시간이 `reviewTime`인 화면을 만들고 불러온다. `PATCH`는 `saved`를 돌려준다.
    static func loaded(
        reviewTime: String,
        step: Int?,
        saved: String = "21:00"
    ) async -> SettingsTimePickerHarness {
        let harness = SettingsTimePickerHarness(
            me: SettingsScreenFixtures.me(reviewEnabled: true, reviewTime: reviewTime),
            settingsAPI: FakeSettingsAPI(
                .success(SettingsChangeFixtures.settings(reviewTime: saved, hidePreview: false))),
            reviewTimeStepMinutes: step
        )
        await harness.model.load()
        return harness
    }
}
