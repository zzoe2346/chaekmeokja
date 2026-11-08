import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct AppLaunchTests {
    @Test(
        "IOS-17 V1 minSupportedVersion 1.2.0, 앱 1.1.9 → .updateRequired, GET /me 0번 / 앱 1.2.0 → .updateRequired 아님. 대조군: 앱 1.10.0, 서버 1.9.0 → 막지 않음. 서버 abc → 막지 않음"
    )
    func blocksOlderAppVersion() async {
        let storage = TestDefaults()
        defer { storage.tearDown() }

        // 앱 1.1.9 < 1.2.0
        let older = LaunchHarness(
            appVersion: "1.1.9",
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config(minSupportedVersion: "1.2.0"))),
            defaults: storage.defaults
        )
        await older.model.start()
        #expect(older.model.state == .updateRequired)
        #expect(older.meAPI.callCount == 0)

        // 앱 1.2.0 = 1.2.0
        let same = LaunchHarness(
            appVersion: "1.2.0",
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config(minSupportedVersion: "1.2.0"))),
            defaults: storage.defaults
        )
        await same.model.start()
        #expect(same.model.state != .updateRequired)

        // 대조군: 문자열 비교가 아니다
        let numeric = LaunchHarness(
            appVersion: "1.10.0",
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config(minSupportedVersion: "1.9.0"))),
            defaults: storage.defaults
        )
        await numeric.model.start()
        #expect(numeric.model.state != .updateRequired)

        // 대조군: 서버 값을 숫자로 못 읽으면 막지 않는다
        let unreadable = LaunchHarness(
            appVersion: "1.0.0",
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config(minSupportedVersion: "abc"))),
            defaults: storage.defaults
        )
        await unreadable.model.start()
        #expect(unreadable.model.state != .updateRequired)
    }

    @Test(
        "IOS-17 V2 /app-config 연결 실패, 둔 값의 최소 버전이 앱보다 높음 → .updateRequired / 둔 값이 낮음 → 다음 단계로 감"
    )
    func usesStoredConfigWhenOffline() async {
        // 둔 값이 앱보다 높음
        let higherStorage = TestDefaults()
        defer { higherStorage.tearDown() }
        AppConfigStore(defaults: higherStorage.defaults)
            .saveConfig(LaunchFixtures.config(minSupportedVersion: "2.0.0"))
        let blocked = LaunchHarness(
            appVersion: "1.0.0",
            tokens: nil,
            appConfigAPI: FakeAppConfigAPI(.failure(LaunchFixtures.offline)),
            defaults: higherStorage.defaults
        )
        await blocked.model.start()
        #expect(blocked.model.state == .updateRequired)

        // 둔 값이 앱보다 낮음 → 다음 단계(토큰 없음 → 로그인)
        let lowerStorage = TestDefaults()
        defer { lowerStorage.tearDown() }
        AppConfigStore(defaults: lowerStorage.defaults)
            .saveConfig(LaunchFixtures.config(minSupportedVersion: "0.9.0"))
        let passed = LaunchHarness(
            appVersion: "1.0.0",
            tokens: nil,
            appConfigAPI: FakeAppConfigAPI(.failure(LaunchFixtures.offline)),
            defaults: lowerStorage.defaults
        )
        await passed.model.start()
        #expect(passed.model.state == .signIn)
    }

    @Test("IOS-17 V3 /app-config 연결 실패, 둔 값 없음 → .launchFailed, GET /me 0번. 다시 시도에 200 → 다음 단계로 감")
    func failsWithoutStoredConfigThenRetries() async {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = LaunchHarness(
            appVersion: "1.0.0",
            appConfigAPI: FakeAppConfigAPI(
                .failure(LaunchFixtures.offline),
                .success(LaunchFixtures.config(minSupportedVersion: "1.0.0"))
            ),
            defaults: storage.defaults
        )

        await harness.model.start()
        #expect(harness.model.state == .launchFailed)
        #expect(harness.meAPI.callCount == 0)

        // 다시 시도
        await harness.model.start()
        #expect(harness.appConfigAPI.callCount == 2)
        #expect(harness.model.state == .main)
    }

    @Test(
        "IOS-17 V4 /app-config 200 → 새 AppConfigStore 인스턴스가 같은 minSupportedVersion, agreements, bookTitleMaxLength를 읽는다"
    )
    func storesReceivedConfig() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let received = LaunchFixtures.config(
            minSupportedVersion: "1.0.3",
            agreements: Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02"),
            bookTitleMaxLength: 77
        )
        let harness = LaunchHarness(
            appVersion: "1.0.3",
            appConfigAPI: FakeAppConfigAPI(.success(received)),
            defaults: storage.defaults
        )

        await harness.model.start()

        let loaded = try #require(AppConfigStore(defaults: storage.defaults).loadConfig())
        #expect(loaded.minSupportedVersion == "1.0.3")
        #expect(loaded.agreements == Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02"))
        #expect(loaded.bookTitleMaxLength == 77)
    }

    @Test("IOS-17 V5 S19 버튼 → 연 주소가 Info.plist AppStoreURL과 같다")
    func updateButtonOpensAppStore() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = LaunchHarness(
            appVersion: "1.1.9",
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config(minSupportedVersion: "1.2.0"))),
            defaults: storage.defaults
        )
        await harness.model.start()
        try #require(harness.model.state == .updateRequired)

        harness.model.openAppStore()

        let value = try #require(Bundle.main.object(forInfoDictionaryKey: "AppStoreURL") as? String)
        let expected = try #require(URL(string: value))
        #expect(harness.urlOpener.openedURLs == [expected])
    }
}
