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
struct SettingsPermissionTests {
    @Test("SET-01 V6 권한 notDetermined, 토글 켬, 허락 → 묻기 1번, 등록 1번, PATCH {reviewEnabled: true, timeZone: 기기 시간대}")
    func grantingPermissionRegistersAndPatches() async throws {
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
        #expect(harness.model.reviewEnabled == true)
        #expect(harness.model.showsPermissionBanner == false)
    }

    @Test(
        "SET-01 V7 notDetermined에서 거절 / denied에서 켬 → 토글 끔, 권한 띠, PATCH 0번, 등록 0번. 대조군 authorized → 묻기 0번, 등록 1번, PATCH 1번"
    )
    func refusedOrDeniedPermissionShowsBanner() async throws {
        #expect(
            SettingsModel.permissionBannerText == "기기에서 알림이 꺼져 있어서 복습 알림을 보낼 수 없어요"
                || SettingsModel.permissionBannerText == "기기에서 알림이 꺼져 있어서 오늘의 문장 알림을 보낼 수 없어요")

        // notDetermined에서 거절
        let refused = await SettingsPermissionHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: false),
            settingsAPI: FakeSettingsAPI(
                .success(SettingsChangeFixtures.settings(reviewEnabled: true, hidePreview: false))),
            authorizer: SettingsPermissionFakeAuthorizer(status: .notDetermined, grants: false)
        )

        await refused.model.setReviewEnabled(true)
        await settle()

        #expect(refused.authorizer.requestCallCount == 1)
        #expect(refused.model.reviewEnabled == false)
        #expect(refused.model.showsPermissionBanner == true)
        #expect(refused.settingsAPI.callCount == 0)
        #expect(refused.push.registerCount == 0)

        // denied에서 켬
        let denied = await SettingsPermissionHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: false),
            settingsAPI: FakeSettingsAPI(
                .success(SettingsChangeFixtures.settings(reviewEnabled: true, hidePreview: false))),
            authorizer: SettingsPermissionFakeAuthorizer(status: .denied)
        )

        await denied.model.setReviewEnabled(true)
        await settle()

        #expect(denied.authorizer.requestCallCount == 0)
        #expect(denied.model.reviewEnabled == false)
        #expect(denied.model.showsPermissionBanner == true)
        #expect(denied.settingsAPI.callCount == 0)
        #expect(denied.push.registerCount == 0)

        // 대조군: authorized에서 켬
        let authorized = await SettingsPermissionHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: false),
            settingsAPI: FakeSettingsAPI(
                .success(SettingsChangeFixtures.settings(reviewEnabled: true, hidePreview: false))),
            authorizer: SettingsPermissionFakeAuthorizer(status: .authorized)
        )

        await authorized.model.setReviewEnabled(true)
        await waitUntil { authorized.settingsAPI.callCount >= 1 }
        await settle()

        #expect(authorized.authorizer.requestCallCount == 0)
        #expect(authorized.push.registerCount == 1)
        #expect(authorized.settingsAPI.callCount == 1)
        #expect(authorized.model.reviewEnabled == true)
        #expect(authorized.model.showsPermissionBanner == false)
    }

    @Test("SET-01 V8 토글 끔 → PATCH {reviewEnabled: false}, timeZone 키 없음, 등록 0번")
    func turningOffPatchesWithoutTimeZone() async throws {
        let harness = await SettingsPermissionHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: true),
            settingsAPI: FakeSettingsAPI(
                .success(SettingsChangeFixtures.settings(reviewEnabled: false, hidePreview: false))),
            authorizer: SettingsPermissionFakeAuthorizer(status: .authorized)
        )

        await harness.model.setReviewEnabled(false)
        await waitUntil { harness.settingsAPI.callCount >= 1 }
        await settle()

        #expect(harness.settingsAPI.calls == [SettingsChange(reviewEnabled: false)])
        #expect(harness.push.registerCount == 0)
        #expect(harness.authorizer.requestCallCount == 0)
        #expect(harness.model.reviewEnabled == false)
    }

    @Test(
        "SET-01 V8b 권한 authorized, 등록이 실패해도 켬 → PATCH 1번(reviewEnabled: true, timeZone), 토글 켬 유지. 대조군 denied → PATCH 0번"
    )
    func registerFailureStillPatches() async throws {
        let failing = await SettingsPermissionHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: false),
            settingsAPI: FakeSettingsAPI(
                .success(SettingsChangeFixtures.settings(reviewEnabled: true, hidePreview: false))),
            authorizer: SettingsPermissionFakeAuthorizer(status: .authorized),
            push: SettingsPermissionFakePush(failsLater: true)
        )

        await failing.model.setReviewEnabled(true)
        await waitUntil { failing.settingsAPI.callCount >= 1 }
        await settle()

        #expect(failing.push.registerCount == 1)
        #expect(
            failing.settingsAPI.calls == [
                SettingsChange(reviewEnabled: true, timeZone: SettingsPermissionFixtures.deviceTimeZone)
            ])
        #expect(failing.model.reviewEnabled == true)

        // 대조군: denied
        let denied = await SettingsPermissionHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: false),
            settingsAPI: FakeSettingsAPI(
                .success(SettingsChangeFixtures.settings(reviewEnabled: true, hidePreview: false))),
            authorizer: SettingsPermissionFakeAuthorizer(status: .denied),
            push: SettingsPermissionFakePush(failsLater: true)
        )

        await denied.model.setReviewEnabled(true)
        await settle()

        #expect(denied.settingsAPI.callCount == 0)
        #expect(denied.model.reviewEnabled == false)
    }

    @Test("SET-01 V9 reviewEnabled true, 권한 denied로 설정이 보임 → 띠 있음, 토글 켬 그대로 / 앞으로 오고 authorized → 띠 없음")
    func deniedPermissionBannerFollowsSystemSetting() async throws {
        let harness = await SettingsPermissionHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: true),
            settingsAPI: FakeSettingsAPI(
                .success(SettingsChangeFixtures.settings(reviewEnabled: true, hidePreview: false))),
            authorizer: SettingsPermissionFakeAuthorizer(status: .denied)
        )
        await settle()

        #expect(harness.model.showsPermissionBanner == true)
        #expect(harness.model.reviewEnabled == true)
        #expect(harness.settingsAPI.callCount == 0)

        harness.authorizer.setStatus(.authorized)
        await harness.model.sceneBecameActive()
        await waitUntil { harness.model.showsPermissionBanner == false }

        #expect(harness.model.showsPermissionBanner == false)
        #expect(harness.model.reviewEnabled == true)
    }
}
