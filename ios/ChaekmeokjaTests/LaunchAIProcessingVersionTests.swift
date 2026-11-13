import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct LaunchAIProcessingVersionTests {
    /// `/app-config`가 주는 지금 버전. 세 값을 서로 다르게 둬 칸이 바뀌어 비교되지 않는지 본다.
    private static let current = Agreements(
        termsVersion: "2026-10-01", privacyVersion: "2026-10-02", aiProcessingVersion: "2026-11-13")

    @Test(
        "AUTH-05 V13 앱 열기: GET /me의 agreements에서 aiProcessingVersion만 /app-config와 다름 → .agreement / null → .agreement / 세 버전 모두 같음 → .main"
    )
    func aiProcessingVersionMismatchShowsAgreement() async {
        let cases: [(Agreements, AppState)] = [
            (
                Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02", aiProcessingVersion: "2026-10-01"),
                .agreement
            ),
            (
                Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02", aiProcessingVersion: nil),
                .agreement
            ),
            (
                Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02", aiProcessingVersion: "2026-11-13"),
                .main
            ),
        ]
        for (meAgreements, expected) in cases {
            let storage = TestDefaults()
            defer { storage.tearDown() }
            let harness = LaunchHarness(
                appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config(agreements: Self.current))),
                meAPI: FakeMeAPI(.success(LaunchFixtures.me(agreements: meAgreements))),
                defaults: storage.defaults
            )

            await harness.model.start()

            #expect(harness.model.state == expected)
            #expect(harness.meAPI.callCount == 1)
        }
    }

    @Test(
        "AUTH-05 V15 오프라인 앱 열기(GET /me 연결 실패): 기기에 저장된 확인 기록이 AI 버전 없는 옛 형식(JSON에 키 없음) → 읽기에 실패하지 않고 .launchFailed / 세 버전이 모두 같은 기록 → .main"
    )
    func offlineOldConfirmedRecordFailsLaunch() async throws {
        // 옛 형식: 이 기능 전 앱이 남긴 JSON, aiProcessingVersion 키가 없다
        let oldStorage = TestDefaults()
        defer { oldStorage.tearDown() }
        let oldRecord = #"{"termsVersion":"2026-10-01","privacyVersion":"2026-10-02"}"#
        oldStorage.defaults.set(Data(oldRecord.utf8), forKey: "confirmedAgreements")

        let loaded = try #require(AppConfigStore(defaults: oldStorage.defaults).loadConfirmedAgreements())
        #expect(
            loaded == Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02", aiProcessingVersion: nil))

        let oldHarness = LaunchHarness(
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config(agreements: Self.current))),
            meAPI: FakeMeAPI(.failure(LaunchFixtures.offline)),
            defaults: oldStorage.defaults
        )

        await oldHarness.model.start()

        #expect(oldHarness.model.state == .launchFailed)

        // 세 버전이 모두 같은 기록
        let currentStorage = TestDefaults()
        defer { currentStorage.tearDown() }
        AppConfigStore(defaults: currentStorage.defaults).saveConfirmedAgreements(
            Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02", aiProcessingVersion: "2026-11-13"))
        let currentHarness = LaunchHarness(
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config(agreements: Self.current))),
            meAPI: FakeMeAPI(.failure(LaunchFixtures.offline)),
            defaults: currentStorage.defaults
        )

        await currentHarness.model.start()

        #expect(currentHarness.model.state == .main)
    }
}
