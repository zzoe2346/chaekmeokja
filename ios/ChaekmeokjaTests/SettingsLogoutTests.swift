import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct SettingsLogoutTests {
    @Test(
        "SET-04 V15 큐에 안 올라간 사진 2장, 로그아웃 확인 → 알림, 기기 해제 0번, POST /auth/logout 0번, 원격 알림 해제 0번, 토큰 그대로, .main. 대조군: 0장 → 기기 해제 1번, 원격 알림 해제 1번, POST /auth/logout 1번, 토큰 없음, .signIn"
    )
    func pendingPhotosBlockLogout() async throws {
        let photoRoot = UploadQueueDirectory()
        let seeder = PhotoSeeder(root: photoRoot.url, userId: LibraryFixtures.userA, start: Date())
        let first = try await seeder.captured(at: Date())
        let second = try await seeder.captured(at: Date())
        let photoAPI = FakePhotoUploadAPI()
        photoAPI.failRegister(key: first.key, with: UploadQueueFixtures.offline)
        photoAPI.failRegister(key: second.key, with: UploadQueueFixtures.offline)
        let harness = SettingsLogoutHarness(photoRoot: photoRoot, photoAPI: photoAPI)
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        let queue = try #require(harness.model.uploadQueue)
        try #require(await queue.pendingCount() == 2)
        let settings = harness.model.makeSettingsModel()

        settings.requestLogout()
        #expect(settings.isLogoutConfirmPresented)
        await settings.confirmLogout()
        await harness.settle()

        #expect(settings.logoutBlockedCount == 2)
        #expect(
            ["사진 2장을 올리고 있어요. 모두 올라간 뒤에 로그아웃할 수 있어요.", "사진 2장을 올리고 있어요. 모두 올라간 뒤에 로그아웃할 수 있어요"].contains(
                settings.logoutBlockedMessage))
        #expect(harness.unregisterAPI.calls.isEmpty)
        #expect(harness.authAPI.logoutCallCount == 0)
        #expect(harness.registerer.unregisterCount == 0)
        #expect(harness.tokenStore.load() == LaunchFixtures.tokens)
        #expect(harness.model.state == .main)
        #expect(await harness.model.logout() == .blocked(count: 2))

        // 대조군: 안 올라간 사진 0장
        let empty = SettingsLogoutHarness()
        defer { empty.tearDown() }
        await empty.model.start()
        try #require(empty.model.state == .main)
        let emptySettings = empty.model.makeSettingsModel()

        emptySettings.requestLogout()
        await emptySettings.confirmLogout()

        #expect(emptySettings.logoutBlockedCount == nil)
        #expect(empty.unregisterAPI.calls.map(\.deviceId) == ["D1"])
        #expect(empty.registerer.unregisterCount == 1)
        #expect(empty.authAPI.logoutCallCount == 1)
        #expect(empty.tokenStore.load() == nil)
        #expect(empty.model.state == .signIn)
    }

    @Test(
        "SET-04 V16 deviceId \"D1\" → DELETE /me/devices/D1. 응답 404 / 연결 실패 / 500 → 셋 다 원격 알림 해제 1번, 토큰 없음, .signIn / deviceId 없음 → 기기 해제 0번, 나머지 같음"
    )
    func logoutUnregistersSavedDevice() async throws {
        let failures = [
            SettingsLogoutFixtures.notFound,
            SettingsLogoutFixtures.offline,
            SettingsLogoutFixtures.serverError,
        ]
        for failure in failures {
            let harness = SettingsLogoutHarness(deviceId: "D1", unregisterResult: .failure(failure))
            defer { harness.tearDown() }
            await harness.model.start()
            try #require(harness.model.state == .main)

            let result = await harness.model.logout()

            #expect(result == .done)
            #expect(harness.unregisterAPI.calls.map(\.deviceId) == ["D1"])
            #expect(harness.registerer.unregisterCount == 1)
            #expect(harness.authAPI.logoutCallCount == 1)
            #expect(harness.tokenStore.load() == nil)
            #expect(harness.model.state == .signIn)
        }

        // deviceId 없음
        let noDevice = SettingsLogoutHarness(deviceId: nil)
        defer { noDevice.tearDown() }
        await noDevice.model.start()
        try #require(noDevice.model.state == .main)

        let result = await noDevice.model.logout()

        #expect(result == .done)
        #expect(noDevice.unregisterAPI.calls.isEmpty)
        #expect(noDevice.registerer.unregisterCount == 1)
        #expect(noDevice.authAPI.logoutCallCount == 1)
        #expect(noDevice.tokenStore.load() == nil)
        #expect(noDevice.model.state == .signIn)
    }

    @Test("SET-04 V17 기기 해제가 POST /auth/logout보다 먼저, 해제 때 토큰은 지우기 전 그대로")
    func unregisterRunsBeforeAuthLogout() async throws {
        let harness = SettingsLogoutHarness(deviceId: "D1")
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)

        await harness.model.logout()

        let call = try #require(harness.unregisterAPI.calls.first)
        #expect(call.deviceId == "D1")
        #expect(call.tokensAtCall == LaunchFixtures.tokens)
        #expect(call.logoutCountAtCall == 0)
        #expect(harness.authAPI.logoutCallCount == 1)
    }

    @Test("SET-04 V18 설정에서 로그아웃 확인 뒤 서재 캐시 파일 없음, 둔 agreements 없음")
    func logoutFromSettingsClearsCacheAndAgreements() async throws {
        let harness = SettingsLogoutHarness()
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        await harness.fillLibraryCache()
        try #require(FileManager.default.fileExists(atPath: harness.libraryCacheFile.path))
        try #require(harness.configStore.loadConfirmedAgreements() != nil)
        let settings = harness.model.makeSettingsModel()

        settings.requestLogout()
        await settings.confirmLogout()

        #expect(harness.model.state == .signIn)
        #expect(!FileManager.default.fileExists(atPath: harness.libraryCacheFile.path))
        #expect(harness.cache.load(userID: LibraryFixtures.userA) == nil)
        #expect(harness.configStore.loadConfirmedAgreements() == nil)
    }

    @Test("SET-04 V19 로그아웃이 도는 동안 한 번 더 부름 → 둘째는 무시, 기기 해제 합 1번, POST /auth/logout 합 1번")
    func secondLogoutWhileRunningIsIgnored() async throws {
        let gate = UploadGate()
        let harness = SettingsLogoutHarness(deviceId: "D1", gate: gate)
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)

        let model = harness.model
        let first = Task { await model.logout() }
        try #require(await UploadCleanupWaiting.until { harness.unregisterAPI.calls.count == 1 })

        let second = await harness.model.logout()
        #expect(second == .ignored)

        gate.open()
        #expect(await first.value == .done)
        await harness.settle()

        #expect(harness.unregisterAPI.calls.count == 1)
        #expect(harness.authAPI.logoutCallCount == 1)
        #expect(harness.model.state == .signIn)
    }

    @Test("SET-04 V20 AuthEvent.loggedOut → 원격 알림 해제 1번, 기기 해제 0번")
    func loggedOutEventUnregistersRemoteNotifications() async throws {
        let harness = SettingsLogoutHarness(deviceId: "D1")
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)

        harness.tokenStore.clear()
        harness.model.handle(.loggedOut)
        await harness.settle()

        #expect(harness.registerer.unregisterCount == 1)
        #expect(harness.unregisterAPI.calls.isEmpty)
    }

    @Test("SET-04 V20b AuthEvent.loggedOut → .signIn, 서재 캐시 없음")
    func loggedOutEventGoesToSignInAndClearsCache() async throws {
        let harness = SettingsLogoutHarness(deviceId: "D1")
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        await harness.fillLibraryCache()
        try #require(FileManager.default.fileExists(atPath: harness.libraryCacheFile.path))

        harness.tokenStore.clear()
        harness.model.handle(.loggedOut)

        #expect(harness.model.state == .signIn)
        #expect(!FileManager.default.fileExists(atPath: harness.libraryCacheFile.path))
        #expect(harness.cache.load(userID: LibraryFixtures.userA) == nil)
    }

    @Test("SET-04 V21 확인 시트에서 취소 → 서버 호출 0번, .main")
    func cancelLogoutCallsNothing() async throws {
        let harness = SettingsLogoutHarness(deviceId: "D1")
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        let settings = harness.model.makeSettingsModel()

        settings.requestLogout()
        #expect(settings.isLogoutConfirmPresented)
        settings.cancelLogout()
        await harness.settle()

        #expect(!settings.isLogoutConfirmPresented)
        #expect(harness.unregisterAPI.calls.isEmpty)
        #expect(harness.authAPI.logoutCallCount == 0)
        #expect(harness.registerer.unregisterCount == 0)
        #expect(harness.tokenStore.load() == LaunchFixtures.tokens)
        #expect(harness.model.state == .main)
    }
}
