import APIClient
import Foundation
import Testing
import UserNotifications

@testable import Chaekmeokja

@Suite
@MainActor
struct DeviceRegisterTests {
    private typealias Fixtures = DeviceRegisterFixtures

    @Test(
        "RVW-01 V50 권한 authorized → .main이 됨 → 원격 등록 1번 / provisional → 1번 / denied·notDetermined → 0번. 넷 다 권한 묻기 0번"
    )
    func registersOnlyWhenAuthorized() async throws {
        let cases: [(UNAuthorizationStatus, Int)] = [
            (.authorized, 1),
            (.provisional, 1),
            (.denied, 0),
            (.notDetermined, 0),
        ]
        for (status, expected) in cases {
            let harness = DeviceRegisterHarness(status: status)
            defer { harness.tearDown() }
            await harness.model.start()
            try #require(harness.model.state == .main)

            await harness.waitForEnteredMain()

            #expect(harness.registerer.registerCount == expected, "\(status.rawValue)")
            #expect(harness.authorizer.requestCallCount == 0, "\(status.rawValue)")
            #expect(harness.registerer.unregisterCount == 0, "\(status.rawValue)")
        }
    }

    @Test(
        "RVW-01 V51 .main에서 토큰 바이트 0xAB 0x01 받음 → PUT /me/devices/{deviceId} 1번, 본문 platform \"ios\", pushToken \"ab01\", appVersion = CFBundleShortVersionString"
    )
    func sendsLowercaseHexTokenInMain() async throws {
        let version = try #require(Fixtures.bundleVersion)
        let harness = DeviceRegisterHarness(appVersion: version)
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        await harness.waitForEnteredMain()
        try #require(harness.devicesAPI.calls.isEmpty)

        await harness.model.didRegisterForRemoteNotifications(deviceToken: Fixtures.token)
        await harness.waitUntil { !harness.devicesAPI.calls.isEmpty }
        await harness.settle()

        // platform "ios"와 경로는 APIClient 패키지 테스트(V57)가 본다.
        #expect(
            harness.devicesAPI.calls == [
                DeviceRegisterCall(deviceId: harness.deviceId, pushToken: "ab01", appVersion: version)
            ]
        )
    }

    @Test(
        "RVW-01 V52 deviceId가 UUID 모양, 새 DeviceIdentity 인스턴스가 같은 값을 읽음 / UserDefaults를 비우면 다른 값"
    )
    func deviceIdIsStableUntilDefaultsCleared() throws {
        let suiteName = "com.chaekmeokja.tests.deviceidentity.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let defaults = try #require(UserDefaults(suiteName: suiteName))

        let first = DeviceIdentity(defaults: defaults).deviceId

        #expect(UUID(uuidString: first) != nil)
        #expect(defaults.string(forKey: "deviceId") == first)
        let again = DeviceIdentity(defaults: try #require(UserDefaults(suiteName: suiteName))).deviceId
        #expect(again == first)

        defaults.removePersistentDomain(forName: suiteName)
        let cleared = try #require(UserDefaults(suiteName: suiteName))
        let fresh = DeviceIdentity(defaults: cleared).deviceId

        #expect(UUID(uuidString: fresh) != nil)
        #expect(fresh != first)
    }

    @Test("RVW-01 V53 .main 전에 토큰 받음 → PUT 0번, .main이 됨 → 1번 / .signIn에서 토큰 받음 → 0번")
    func holdsTokenUntilMain() async throws {
        // .main 전에 토큰 받음
        let early = DeviceRegisterHarness()
        defer { early.tearDown() }
        try #require(early.model.state != .main)

        await early.model.didRegisterForRemoteNotifications(deviceToken: Fixtures.token)
        await early.settle()

        #expect(early.devicesAPI.calls.isEmpty)

        await early.model.start()
        try #require(early.model.state == .main)
        await early.waitUntil { !early.devicesAPI.calls.isEmpty }
        await early.settle()

        #expect(early.devicesAPI.calls.count == 1)
        #expect(early.devicesAPI.calls.first?.pushToken == "ab01")
        #expect(early.devicesAPI.calls.first?.deviceId == early.deviceId)

        // .signIn에서 토큰 받음
        let signedOut = DeviceRegisterHarness(tokens: nil)
        defer { signedOut.tearDown() }
        await signedOut.model.start()
        try #require(signedOut.model.state == .signIn)

        await signedOut.model.didRegisterForRemoteNotifications(deviceToken: Fixtures.token)
        await signedOut.settle()

        #expect(signedOut.devicesAPI.calls.isEmpty)
    }

    @Test("RVW-01 V54 PUT 실패 → 같은 실행에서 더 보내지 않음. 대조군: 새 토큰을 받음 → 1번 더")
    func failedPutIsNotRetriedButNewTokenIsSent() async throws {
        let harness = DeviceRegisterHarness(
            devicesAPI: DeviceRegisterFakeDevicesAPI(.failure(Fixtures.offline), .success(()))
        )
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        await harness.waitForEnteredMain()

        await harness.model.didRegisterForRemoteNotifications(deviceToken: Fixtures.token)
        await harness.waitUntil { !harness.devicesAPI.calls.isEmpty }
        await harness.settle()
        try #require(harness.devicesAPI.calls.count == 1)

        // 같은 토큰이 다시 와도 이번 실행에서는 보내지 않는다.
        await harness.model.didRegisterForRemoteNotifications(deviceToken: Fixtures.token)
        await harness.settle()

        #expect(harness.devicesAPI.calls.count == 1)
        #expect(harness.model.state == .main)

        // 대조군: 새 토큰
        await harness.model.didRegisterForRemoteNotifications(deviceToken: Fixtures.otherToken)
        await harness.waitUntil { harness.devicesAPI.calls.count >= 2 }
        await harness.settle()

        #expect(harness.devicesAPI.calls.count == 2)
        #expect(harness.devicesAPI.calls.map(\.pushToken) == ["ab01", "cd02"])
    }

    @Test("RVW-01 V66 등록 실패 콜백(didFailToRegister) → PUT 0번, 화면 상태 바뀜 없음")
    func registerFailureIsIgnored() async throws {
        let harness = DeviceRegisterHarness()
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        await harness.waitForEnteredMain()
        try #require(harness.registerer.registerCount == 1)
        let tabBefore = harness.model.selectedTab
        let configBefore = harness.model.config
        let userBefore = harness.model.userID

        harness.model.didFailToRegisterForRemoteNotifications()
        await harness.settle()

        #expect(harness.devicesAPI.calls.isEmpty)
        #expect(harness.model.state == .main)
        #expect(harness.model.selectedTab == tabBefore)
        #expect(harness.model.config == configBefore)
        #expect(harness.model.userID == userBefore)
        #expect(harness.registerer.registerCount == 1)
        #expect(harness.authorizer.requestCallCount == 0)
    }

    @Test("RVW-01 V55 로그아웃 뒤 다른 계정으로 .main → 원격 등록 1번 더, 받은 토큰으로 PUT 1번 더(같은 deviceId)")
    func registersAgainForNextAccount() async throws {
        let harness = DeviceRegisterHarness()
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        try #require(harness.model.userID == LibraryFixtures.userA)
        await harness.waitForEnteredMain()
        try #require(harness.registerer.registerCount == 1)
        await harness.model.didRegisterForRemoteNotifications(deviceToken: Fixtures.token)
        await harness.waitUntil { !harness.devicesAPI.calls.isEmpty }
        await harness.settle()
        try #require(harness.devicesAPI.calls.count == 1)

        await harness.model.logout()
        try #require(harness.model.state == .signIn)
        try await harness.model.signIn()
        try #require(harness.model.state == .main)
        try #require(harness.model.userID == LibraryFixtures.userB)
        await harness.waitForEnteredMain(statusCalls: 2)

        #expect(harness.registerer.registerCount == 2)

        // 시스템이 등록에 답해 토큰을 다시 준다.
        await harness.model.didRegisterForRemoteNotifications(deviceToken: Fixtures.token)
        await harness.waitUntil { harness.devicesAPI.calls.count >= 2 }
        await harness.settle()

        #expect(harness.devicesAPI.calls.count == 2)
        let calls = harness.devicesAPI.calls
        #expect(calls.map(\.pushToken) == ["ab01", "ab01"])
        #expect(calls.map(\.deviceId) == [harness.deviceId, harness.deviceId])
        #expect(harness.authorizer.requestCallCount == 0)
    }
}
