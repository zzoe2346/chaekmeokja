import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// `condition`이 참이 될 때까지 MainActor에 틈을 준다(최대 1000번).
@MainActor
private func waitUntil(_ condition: () -> Bool) async {
    var tries = 0
    while !condition(), tries < 1000 {
        tries += 1
        await Task.yield()
    }
}

/// 다른 작업이 돌 틈을 몇 번 준다.
@MainActor
private func yieldSome() async {
    for _ in 0..<50 { await Task.yield() }
}

@Suite
@MainActor
struct SettingsChangeTests {
    @Test(
        "SET-01 V10 PATCH 500 → 토글이 앞 값, 띠 \"바꾸지 못했어요. 다시 해 주세요\" / 422 → 입력한 내용을 확인해 주세요"
    )
    func failedChangeRevertsAndShowsBanner() async throws {
        // 숨기기 켬에 500
        let hide = await SettingsChangeHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: true, hidePreview: false),
            settingsAPI: FakeSettingsAPI(.failure(SettingsChangeFixtures.serverError))
        )
        #expect(hide.model.banner == nil)

        await hide.model.setHidePreview(true)

        #expect(hide.settingsAPI.callCount == 1)
        #expect(hide.model.hidePreview == false)
        #expect(hide.model.banner == "바꾸지 못했어요. 다시 해 주세요")

        // 알림 끔에 500
        let review = await SettingsChangeHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: true, hidePreview: false),
            settingsAPI: FakeSettingsAPI(.failure(SettingsChangeFixtures.serverError))
        )

        await review.model.setReviewEnabled(false)

        #expect(review.settingsAPI.callCount == 1)
        #expect(review.model.reviewEnabled == true)
        #expect(review.model.banner == "바꾸지 못했어요. 다시 해 주세요")

        // 422 → 앱 문구
        let invalid = await SettingsChangeHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: true, hidePreview: false),
            settingsAPI: FakeSettingsAPI(
                .failure(
                    APIError.server(status: 422, code: "VALIDATION_FAILED", message: "설정 값을 확인해 주세요")))
        )

        await invalid.model.setHidePreview(true)

        #expect(invalid.settingsAPI.callCount == 1)
        #expect(invalid.model.hidePreview == false)
        #expect(invalid.model.banner == "입력한 내용을 확인해 주세요")
    }

    @Test(
        "SET-01 V11 응답 전 숨기기를 켬·끔·켬 → PATCH 3번이 차례로(앞 응답 뒤 다음 요청), 마지막 화면 값이 마지막 응답의 hidePreview"
    )
    func rapidTogglesSendInOrderOneAtATime() async throws {
        let settingsAPI = FakeSettingsAPI(
            .success(SettingsChangeFixtures.settings(hidePreview: true)),
            .success(SettingsChangeFixtures.settings(hidePreview: false)),
            .success(SettingsChangeFixtures.settings(hidePreview: true)),
            holdResponses: true
        )
        let harness = await SettingsChangeHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: true, hidePreview: false),
            settingsAPI: settingsAPI
        )

        let first = Task { await harness.model.setHidePreview(true) }
        await waitUntil { settingsAPI.callCount == 1 }
        #expect(harness.model.hidePreview == true)

        let second = Task { await harness.model.setHidePreview(false) }
        await waitUntil { harness.model.hidePreview == false }
        let third = Task { await harness.model.setHidePreview(true) }
        await waitUntil { harness.model.hidePreview == true }
        await yieldSome()

        // 첫 응답 전에는 다음 요청이 없다
        #expect(settingsAPI.callCount == 1)

        settingsAPI.releaseNext()
        await waitUntil { settingsAPI.callCount == 2 }
        #expect(settingsAPI.callCount == 2)

        settingsAPI.releaseNext()
        await waitUntil { settingsAPI.callCount == 3 }
        #expect(settingsAPI.callCount == 3)

        settingsAPI.releaseNext()
        await first.value
        await second.value
        await third.value

        #expect(settingsAPI.maxInFlight == 1)
        #expect(
            settingsAPI.calls == [
                SettingsChange(hidePreview: true),
                SettingsChange(hidePreview: false),
                SettingsChange(hidePreview: true),
            ])
        #expect(harness.model.hidePreview == true)
    }

    @Test(
        "SET-02 V11b 숨기기 켬·끔 연속, 첫 PATCH 500, 둘째 200 → PATCH 2번이 차례로, 최종 화면 값은 둘째 응답의 hidePreview, 실패 띠 1번"
    )
    func failedFirstThenSucceededSecond() async throws {
        let settingsAPI = FakeSettingsAPI(
            .failure(SettingsChangeFixtures.serverError),
            .success(SettingsChangeFixtures.settings(hidePreview: false)),
            holdResponses: true
        )
        let harness = await SettingsChangeHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: true, hidePreview: false),
            settingsAPI: settingsAPI
        )

        let first = Task { await harness.model.setHidePreview(true) }
        await waitUntil { settingsAPI.callCount == 1 }
        let second = Task { await harness.model.setHidePreview(false) }
        await waitUntil { harness.model.hidePreview == false }
        await yieldSome()

        // 첫 응답 전에는 다음 요청이 없다
        #expect(settingsAPI.callCount == 1)

        settingsAPI.releaseNext()
        await first.value
        await waitUntil { settingsAPI.callCount == 2 }
        #expect(settingsAPI.callCount == 2)
        #expect(harness.model.banner == "바꾸지 못했어요. 다시 해 주세요")

        settingsAPI.releaseNext()
        await second.value

        #expect(settingsAPI.maxInFlight == 1)
        #expect(settingsAPI.calls == [SettingsChange(hidePreview: true), SettingsChange(hidePreview: false)])
        #expect(harness.model.hidePreview == false)
    }

    @Test("SET-02 V14 숨기기 켬 → PATCH {hidePreview: true}, 다른 키 없음")
    func hidePreviewSendsOnlyHidePreview() async throws {
        let harness = await SettingsChangeHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: true, hidePreview: false),
            settingsAPI: FakeSettingsAPI(.success(SettingsChangeFixtures.settings(hidePreview: true)))
        )

        await harness.model.setHidePreview(true)

        #expect(harness.settingsAPI.calls == [SettingsChange(hidePreview: true)])
        #expect(harness.model.hidePreview == true)
        #expect(harness.model.banner == nil)
    }
}
