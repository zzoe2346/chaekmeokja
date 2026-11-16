import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 두 체크(이용약관, 개인정보 처리방침) 동의 화면 모델(AUTH-04, `2026-11-16-user-agreement-two-checks`).
@Suite
@MainActor
struct AgreementTwoChecksTests {
    /// `/app-config`가 주는 지금 버전. 두 값을 서로 다르게 둬 칸이 바뀌어 보내지 않는지 본다.
    private static let current = Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02")
    /// 422 뒤 다시 받은 `/app-config`. 약관 버전만 올랐다.
    private static let termsChanged = Agreements(termsVersion: "2026-12-01", privacyVersion: "2026-10-02")

    @Test(
        "AUTH-04 V8 동의 화면 처음 → 두 체크와 allAgreed 모두 false, canStart false, 시작하기 → POST /me/agreements 0번, .agreement에 남음"
    )
    func startsWithNothingChecked() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = AgreementHarness(defaults: storage.defaults)
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)

        #expect(screen.termsAgreed == false)
        #expect(screen.privacyAgreed == false)
        #expect(screen.allAgreed == false)
        #expect(screen.canStart == false)

        await screen.start()

        #expect(harness.agreementAPI.callCount == 0)
        #expect(harness.model.state == .agreement)
    }

    @Test(
        "AUTH-04 V9 이용약관만 켬, 처리방침만 켬 → 둘 다 allAgreed false, canStart false / 둘 다 켬 → allAgreed true, canStart true"
    )
    func needsBothChecks() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = AgreementHarness(defaults: storage.defaults)
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)

        // 이용약관만
        Self.set(screen, [true, false])
        #expect(screen.allAgreed == false)
        #expect(screen.canStart == false)

        // 개인정보 처리방침만
        Self.set(screen, [false, true])
        #expect(screen.allAgreed == false)
        #expect(screen.canStart == false)

        // 둘 다
        Self.set(screen, [true, true])
        #expect(screen.allAgreed == true)
        #expect(screen.canStart == true)
    }

    @Test(
        "AUTH-04 V10 모두 꺼짐에서 toggleAll() → 둘 다 켜짐 / 다시 toggleAll() → 둘 다 꺼짐 / 하나만 켜진 상태에서 toggleAll() → 둘 다 켜짐 / 둘 켠 뒤 privacyAgreed만 끔 → allAgreed false, canStart false"
    )
    func toggleAllTurnsBothOnAndOff() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = AgreementHarness(defaults: storage.defaults)
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)
        try #require(Self.checks(of: screen) == [false, false])

        screen.toggleAll()
        #expect(Self.checks(of: screen) == [true, true])

        screen.toggleAll()
        #expect(Self.checks(of: screen) == [false, false])

        // 하나만 켜짐: 이용약관
        Self.set(screen, [true, false])
        screen.toggleAll()
        #expect(Self.checks(of: screen) == [true, true])

        // 하나만 켜짐: 개인정보 처리방침
        Self.set(screen, [false, true])
        screen.toggleAll()
        #expect(Self.checks(of: screen) == [true, true])

        // 둘 켠 뒤 개인정보 처리방침만 끔
        screen.privacyAgreed = false
        #expect(screen.allAgreed == false)
        #expect(screen.canStart == false)
    }

    @Test(
        "AUTH-04 V11 둘을 켜고 시작하기 → POST /me/agreements 1번, 본문 키가 termsVersion, privacyVersion 둘뿐(ageConfirmed, aiProcessingVersion 없음), 값이 /app-config 값(서로 다르게 둔 가짜: \"2026-10-01\", \"2026-10-02\"), 200 → .main"
    )
    func startsWithTwoChecksAndSendsTwoVersions() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = AgreementHarness(
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config(agreements: Self.current))),
            agreementAPI: FakeAgreementAPI(.success(())),
            defaults: storage.defaults
        )
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)

        screen.termsAgreed = true
        screen.privacyAgreed = true
        await screen.start()

        #expect(harness.agreementAPI.callCount == 1)
        #expect(
            harness.agreementAPI.sent == [Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02")]
        )

        // 화면 모델이 넘긴 값을 JSON으로 바꾼 키. 본문을 실제로 만드는 것은 AgreementAPI다(V12).
        let sent = try #require(harness.agreementAPI.sent.first)
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(sent))
        let keys = try #require(object as? [String: Any]).keys
        #expect(Set(keys) == ["termsVersion", "privacyVersion"])

        #expect(harness.model.state == .main)
    }

    @Test(
        "AUTH-04 V14 POST 422 → /app-config 1번 더 받음, .agreement에 남음, 두 체크는 켜진 채, 자동 재전송 없음(POST 합 1번) / 다시 받은 약관 버전이 \"2026-12-01\" → 시작하기 → 두 번째 POST의 termsVersion \"2026-12-01\", 200 → .main"
    )
    func keepsChecksOn422AndSendsNewTermsVersion() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = AgreementHarness(
            appConfigAPI: FakeAppConfigAPI(
                .success(LaunchFixtures.config(agreements: Self.current)),
                .success(LaunchFixtures.config(agreements: Self.termsChanged))
            ),
            agreementAPI: FakeAgreementAPI(.failure(AgreementFixtures.versionMismatch), .success(())),
            defaults: storage.defaults
        )
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)
        try #require(harness.appConfigAPI.callCount == 1)

        Self.set(screen, [true, true])
        try #require(screen.canStart == true)
        await screen.start()

        #expect(harness.appConfigAPI.callCount == 2)
        #expect(harness.model.state == .agreement)
        #expect(Self.checks(of: screen) == [true, true])
        #expect(harness.agreementAPI.callCount == 1)

        // 사용자가 체크를 건드리지 않고 시작하기를 다시 누른다
        await screen.start()

        let sent = harness.agreementAPI.sent
        try #require(sent.count == 2)
        #expect(sent[1].termsVersion == "2026-12-01")
        #expect(sent[1].privacyVersion == "2026-10-02")
        #expect(harness.model.state == .main)
    }

    @Test(
        "AUTH-04 V16 이용약관 \"보기\" → TermsURL / 처리방침 \"보기\" → PrivacyURL. 두 번 모두 두 체크 값은 바뀌지 않음"
    )
    func openLinksWithoutChangingChecks() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = AgreementHarness(defaults: storage.defaults)
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)

        let termsValue = try #require(Bundle.main.object(forInfoDictionaryKey: "TermsURL") as? String)
        let privacyValue = try #require(Bundle.main.object(forInfoDictionaryKey: "PrivacyURL") as? String)
        let terms = try #require(URL(string: termsValue))
        let privacy = try #require(URL(string: privacyValue))

        // 켜진 것과 꺼진 것을 섞어 어느 쪽으로도 바뀌지 않는지 본다.
        let mixed = [true, false]
        Self.set(screen, mixed)

        // 이용약관 보기
        screen.openTerms()
        #expect(harness.urlOpener.openedURLs == [terms])
        #expect(Self.checks(of: screen) == mixed)

        // 개인정보 처리방침 보기
        screen.openPrivacy()
        #expect(harness.urlOpener.openedURLs == [terms, privacy])
        #expect(Self.checks(of: screen) == mixed)
    }

    // MARK: - 도우미

    /// 두 체크를 이용약관, 개인정보 처리방침 순으로 켜고 끈다.
    private static func set(_ screen: AgreementModel, _ checks: [Bool]) {
        screen.termsAgreed = checks[0]
        screen.privacyAgreed = checks[1]
    }

    /// 두 체크 값, 이용약관, 개인정보 처리방침 순.
    private static func checks(of screen: AgreementModel) -> [Bool] {
        [screen.termsAgreed, screen.privacyAgreed]
    }
}
