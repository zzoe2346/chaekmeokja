import APIClient
import Foundation
import Testing
import UserNotifications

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

/// 이미 시작된 일이 더 일어날 틈을 준다. "0번"을 보기 전에 부른다.
@MainActor
private func settle() async {
    for _ in 0..<200 { await Task.yield() }
}

@Suite
@MainActor
struct SettingsShareTests {
    @Test(
        "SET-01 V36 꺼낸 뒤에도 S17 알림 켜기, 권한 notDetermined·허락 → 묻기 1번, 등록 1번, PATCH {reviewEnabled: true, timeZone}, notificationAsked 키 없음"
    )
    func settingsTurnOnStillAsksOnceAndPatches() async throws {
        let harness = await SettingsPermissionHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: false),
            settingsAPI: FakeSettingsAPI(
                .success(SettingsChangeFixtures.settings(reviewEnabled: true, hidePreview: false))),
            authorizer: SettingsPermissionFakeAuthorizer(status: .notDetermined, grants: true)
        )

        await harness.model.setReviewEnabled(true)
        await waitUntil { harness.settingsAPI.callCount >= 1 }
        await settle()

        #expect(harness.authorizer.requestCallCount == 1)
        #expect(harness.push.registerCount == 1)
        #expect(
            harness.settingsAPI.calls == [
                SettingsChange(reviewEnabled: true, timeZone: SettingsPermissionFixtures.deviceTimeZone)
            ])
        let sent = try #require(harness.settingsAPI.calls.first)
        #expect(sent.notificationAsked == nil)
        #expect(harness.model.reviewEnabled == true)
    }

    @Test("SET-01 V36 NotificationPermission.granted: notDetermined → 묻기 1번, 허락이면 true, 거절이면 false")
    func grantedAsksOnceWhenNotDetermined() async throws {
        let allowing = SettingsPermissionFakeAuthorizer(status: .notDetermined, grants: true)
        let allowed = await NotificationPermission.granted(allowing)
        #expect(allowed == true)
        #expect(allowing.requestCallCount == 1)

        let refusing = SettingsPermissionFakeAuthorizer(status: .notDetermined, grants: false)
        let refused = await NotificationPermission.granted(refusing)
        #expect(refused == false)
        #expect(refusing.requestCallCount == 1)
    }

    @Test("SET-01 V36 granted: authorized·provisional·ephemeral → 묻기 0번, true / denied → 0번, false")
    func grantedDoesNotAskWhenDecided() async throws {
        for status in [UNAuthorizationStatus.authorized, .provisional, .ephemeral] {
            let authorizer = SettingsPermissionFakeAuthorizer(status: status, grants: false)
            let result = await NotificationPermission.granted(authorizer)
            #expect(result == true)
            #expect(authorizer.requestCallCount == 0)
        }

        let denied = SettingsPermissionFakeAuthorizer(status: .denied, grants: true)
        let result = await NotificationPermission.granted(denied)
        #expect(result == false)
        #expect(denied.requestCallCount == 0)
    }
}
