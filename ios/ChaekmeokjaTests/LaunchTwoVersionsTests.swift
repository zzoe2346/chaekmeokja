import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct LaunchTwoVersionsTests {
    /// `/app-config`가 주는 지금 버전. 두 값을 서로 다르게 둬 칸이 바뀌어 비교되지 않는지 본다.
    private static let current = Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02")

    @Test(
        "AUTH-04 V13 앱 열기: GET /me의 두 버전이 /app-config와 같음 → .main / 약관 버전만 다름 → .agreement / 처리방침 버전만 다름 → .agreement / agreements null → .agreement"
    )
    func twoVersionsChooseAgreementScreen() async {
        let cases: [(Agreements?, AppState)] = [
            (Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02"), .main),
            (Agreements(termsVersion: "2026-09-01", privacyVersion: "2026-10-02"), .agreement),
            (Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-09-01"), .agreement),
            (nil, .agreement),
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
        "AUTH-04 V15 오프라인 앱 열기(GET /me 연결 실패): 기기에 저장된 확인 기록이 aiProcessingVersion 키가 있는 옛 형식, 두 버전은 /app-config와 같음 → .main / 대조군: 두 버전 중 하나가 다른 기록 → .launchFailed"
    )
    func offlineOldRecordWithAIKeyOpensMain() async {
        // 옛 형식: 네 체크 앱이 남긴 JSON, aiProcessingVersion 키가 있다
        let oldStorage = TestDefaults()
        defer { oldStorage.tearDown() }
        let oldRecord =
            #"{"termsVersion":"2026-10-01","privacyVersion":"2026-10-02","aiProcessingVersion":"2026-11-13"}"#
        oldStorage.defaults.set(Data(oldRecord.utf8), forKey: "confirmedAgreements")
        let oldHarness = LaunchHarness(
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config(agreements: Self.current))),
            meAPI: FakeMeAPI(.failure(LaunchFixtures.offline)),
            defaults: oldStorage.defaults
        )

        await oldHarness.model.start()

        #expect(oldHarness.model.state == .main)

        // 대조군: 두 버전 중 하나가 다른 기록
        let mismatched = [
            Agreements(termsVersion: "2026-09-01", privacyVersion: "2026-10-02"),
            Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-09-01"),
        ]
        for record in mismatched {
            let storage = TestDefaults()
            defer { storage.tearDown() }
            AppConfigStore(defaults: storage.defaults).saveConfirmedAgreements(record)
            let harness = LaunchHarness(
                appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config(agreements: Self.current))),
                meAPI: FakeMeAPI(.failure(LaunchFixtures.offline)),
                defaults: storage.defaults
            )

            await harness.model.start()

            #expect(harness.model.state == .launchFailed)
        }
    }
}
