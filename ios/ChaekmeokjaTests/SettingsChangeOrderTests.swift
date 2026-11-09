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
struct SettingsChangeOrderTests {
    @Test(
        "SET-01 V11 숨기기 켬·끔·켬, 응답 true·false·false → 줄 중간 응답은 화면을 바꾸지 않고(마지막 탭 true 그대로), 끝난 뒤 화면 값이 마지막 응답 false"
    )
    func lastResponseDecidesAndMiddleResponsesDoNotFlip() async throws {
        let settingsAPI = FakeSettingsAPI(
            .success(SettingsChangeFixtures.settings(hidePreview: true)),
            .success(SettingsChangeFixtures.settings(hidePreview: false)),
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
        let third = Task { await harness.model.setHidePreview(true) }
        await waitUntil { harness.model.hidePreview == true }
        await yieldSome()

        #expect(settingsAPI.callCount == 1)
        #expect(harness.model.hidePreview == true)

        // 첫 응답(true) 뒤, 둘째 응답 전
        settingsAPI.releaseNext()
        await first.value
        await waitUntil { settingsAPI.callCount == 2 }
        await yieldSome()

        #expect(settingsAPI.callCount == 2)
        #expect(harness.model.hidePreview == true)

        // 둘째 응답(false) 뒤, 셋째 응답 전
        settingsAPI.releaseNext()
        await second.value
        await waitUntil { settingsAPI.callCount == 3 }
        await yieldSome()

        #expect(settingsAPI.callCount == 3)
        #expect(harness.model.hidePreview == true)

        // 셋째 응답(false)
        settingsAPI.releaseNext()
        await third.value

        #expect(settingsAPI.maxInFlight == 1)
        #expect(
            settingsAPI.calls == [
                SettingsChange(hidePreview: true),
                SettingsChange(hidePreview: false),
                SettingsChange(hidePreview: true),
            ])
        #expect(harness.model.hidePreview == false)
    }

    @Test(
        "SET-02 V11b 서버 값 true에서 숨기기 끔·켬, 첫 PATCH 500 → 둘째 응답 전 화면 true 그대로와 실패 띠, 둘째 200 hidePreview false → 최종 false"
    )
    func failedFirstKeepsQueuedValueUntilSecondResponse() async throws {
        let settingsAPI = FakeSettingsAPI(
            .failure(SettingsChangeFixtures.serverError),
            .success(SettingsChangeFixtures.settings(hidePreview: false)),
            holdResponses: true
        )
        let harness = await SettingsChangeHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: true, hidePreview: true),
            settingsAPI: settingsAPI
        )

        let first = Task { await harness.model.setHidePreview(false) }
        await waitUntil { settingsAPI.callCount == 1 }
        let second = Task { await harness.model.setHidePreview(true) }
        await waitUntil { harness.model.hidePreview == true }
        await yieldSome()

        #expect(settingsAPI.callCount == 1)
        #expect(harness.model.hidePreview == true)

        // 첫 응답(500) 뒤, 둘째 응답 전
        settingsAPI.releaseNext()
        await first.value
        await waitUntil { settingsAPI.callCount == 2 }
        await yieldSome()

        #expect(settingsAPI.callCount == 2)
        #expect(harness.model.hidePreview == true)
        #expect(harness.model.banner == "바꾸지 못했어요. 다시 해 주세요")

        // 둘째 응답(200, hidePreview false)
        settingsAPI.releaseNext()
        await second.value

        #expect(settingsAPI.maxInFlight == 1)
        #expect(settingsAPI.calls == [SettingsChange(hidePreview: false), SettingsChange(hidePreview: true)])
        #expect(harness.model.hidePreview == false)
    }
}
