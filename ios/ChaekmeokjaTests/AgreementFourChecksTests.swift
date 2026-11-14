import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct AgreementFourChecksTests {
    /// `/app-config`가 주는 지금 버전. 세 값을 서로 다르게 둬 칸이 바뀌어 보내지 않는지 본다.
    private static let current = Agreements(
        termsVersion: "2026-10-01", privacyVersion: "2026-10-02", aiProcessingVersion: "2026-11-13")
    /// 422 뒤 다시 받은 `/app-config`. AI 처리 안내 버전만 올랐다.
    private static let aiChanged = Agreements(
        termsVersion: "2026-10-01", privacyVersion: "2026-10-02", aiProcessingVersion: "2026-12-01")

    @Test(
        "AUTH-04 V8 동의 화면 처음 → 네 체크와 allAgreed 모두 false, canStart false, 시작하기 → POST /me/agreements 0번, .agreement에 남음"
    )
    func startsWithNothingChecked() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = AgreementHarness(defaults: storage.defaults)
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)

        #expect(screen.ageConfirmed == false)
        #expect(screen.termsAgreed == false)
        #expect(screen.privacyAgreed == false)
        #expect(screen.aiAgreed == false)
        #expect(screen.allAgreed == false)
        #expect(screen.canStart == false)

        await screen.start()

        #expect(harness.agreementAPI.callCount == 0)
        #expect(harness.model.state == .agreement)
    }

    @Test(
        "AUTH-04 V9 네 항목 중 하나씩만 빼고 셋을 켠 네 경우 → 모두 allAgreed false, canStart false / 넷을 켬 → allAgreed true, canStart true"
    )
    func needsAllFourChecks() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = AgreementHarness(defaults: storage.defaults)
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)

        // 하나씩 뺀 네 경우: 나이, 이용약관, 개인정보 처리방침, AI 처리
        let missingOne: [[Bool]] = [
            [false, true, true, true],
            [true, false, true, true],
            [true, true, false, true],
            [true, true, true, false],
        ]
        for checks in missingOne {
            Self.set(screen, checks)
            #expect(screen.allAgreed == false, "\(checks)")
            #expect(screen.canStart == false, "\(checks)")
        }

        Self.set(screen, [true, true, true, true])
        #expect(screen.allAgreed == true)
        #expect(screen.canStart == true)
    }

    @Test(
        "AUTH-04 V10 모두 꺼짐에서 toggleAll() → 넷 다 켜짐 / 다시 toggleAll() → 넷 다 꺼짐 / 둘만 켜진 상태에서 toggleAll() → 넷 다 켜짐 / 넷 켠 뒤 aiAgreed만 끔 → allAgreed false, canStart false"
    )
    func toggleAllTurnsFourOnAndOff() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = AgreementHarness(defaults: storage.defaults)
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)
        try #require(Self.checks(of: screen) == [false, false, false, false])

        screen.toggleAll()
        #expect(Self.checks(of: screen) == [true, true, true, true])

        screen.toggleAll()
        #expect(Self.checks(of: screen) == [false, false, false, false])

        // 둘만 켜짐
        Self.set(screen, [true, false, true, false])
        screen.toggleAll()
        #expect(Self.checks(of: screen) == [true, true, true, true])

        // 넷 켠 뒤 AI 처리만 끔
        screen.aiAgreed = false
        #expect(screen.allAgreed == false)
        #expect(screen.canStart == false)
    }

    @Test(
        "AUTH-05 V11 넷을 켜고 시작하기 → POST /me/agreements 1번, 본문 ageConfirmed true와 세 버전이 /app-config 값(세 값을 서로 다르게 둔 가짜: \"2026-10-01\", \"2026-10-02\", \"2026-11-13\"), 200 → .main"
    )
    func startsWithFourChecksAndSendsThreeVersions() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = AgreementHarness(
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config(agreements: Self.current))),
            agreementAPI: FakeAgreementAPI(.success(())),
            defaults: storage.defaults
        )
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)

        screen.ageConfirmed = true
        screen.termsAgreed = true
        screen.privacyAgreed = true
        screen.aiAgreed = true
        await screen.start()

        // ageConfirmed true는 AgreementAPI가 본문에 넣는다(V12). 화면 모델은 세 버전을 넘긴다.
        #expect(harness.agreementAPI.callCount == 1)
        #expect(
            harness.agreementAPI.sent == [
                Agreements(
                    termsVersion: "2026-10-01", privacyVersion: "2026-10-02", aiProcessingVersion: "2026-11-13")
            ]
        )
        #expect(harness.model.state == .main)
    }

    @Test(
        "AUTH-05 V14 POST 422 → /app-config 1번 더 받음, .agreement에 남음, 네 체크는 켜진 채, 자동 재전송 없음(POST 합 1번) / 다시 받은 값의 AI 버전이 \"2026-12-01\" → 시작하기 → 두 번째 POST의 aiProcessingVersion \"2026-12-01\", 200 → .main"
    )
    func keepsChecksOn422AndSendsNewAIVersion() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = AgreementHarness(
            appConfigAPI: FakeAppConfigAPI(
                .success(LaunchFixtures.config(agreements: Self.current)),
                .success(LaunchFixtures.config(agreements: Self.aiChanged))
            ),
            agreementAPI: FakeAgreementAPI(.failure(AgreementFixtures.versionMismatch), .success(())),
            defaults: storage.defaults
        )
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)
        try #require(harness.appConfigAPI.callCount == 1)

        Self.set(screen, [true, true, true, true])
        try #require(screen.canStart == true)
        await screen.start()

        #expect(harness.appConfigAPI.callCount == 2)
        #expect(harness.model.state == .agreement)
        #expect(Self.checks(of: screen) == [true, true, true, true])
        #expect(harness.agreementAPI.callCount == 1)

        // 사용자가 체크를 건드리지 않고 시작하기를 다시 누른다
        await screen.start()

        let sent = harness.agreementAPI.sent
        try #require(sent.count == 2)
        #expect(sent[1].aiProcessingVersion == "2026-12-01")
        #expect(harness.model.state == .main)
    }

    @Test(
        "AUTH-05 V16 이용약관 \"보기\" → TermsURL / 처리방침 \"보기\" → PrivacyURL / AI 처리 \"보기\" → PrivacyURL#ai. 세 번 모두 네 체크 값은 바뀌지 않음"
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
        let privacyAI = try #require(URL(string: privacyValue + "#ai"))

        // 켜진 것과 꺼진 것을 섞어 어느 쪽으로도 바뀌지 않는지 본다.
        let mixed = [true, false, true, false]
        Self.set(screen, mixed)

        // 이용약관 보기
        screen.openTerms()
        #expect(harness.urlOpener.openedURLs == [terms])
        #expect(Self.checks(of: screen) == mixed)

        // 개인정보 처리방침 보기
        screen.openPrivacy()
        #expect(harness.urlOpener.openedURLs == [terms, privacy])
        #expect(Self.checks(of: screen) == mixed)

        // AI 처리 보기(개인정보 처리방침의 AI 절을 연다)
        screen.openAIProcessing()
        #expect(harness.urlOpener.openedURLs == [terms, privacy, privacyAI])
        #expect(Self.checks(of: screen) == mixed)
    }

    // MARK: - 도우미

    /// 네 체크를 나이, 이용약관, 개인정보 처리방침, AI 처리 순으로 켜고 끈다.
    private static func set(_ screen: AgreementModel, _ checks: [Bool]) {
        screen.ageConfirmed = checks[0]
        screen.termsAgreed = checks[1]
        screen.privacyAgreed = checks[2]
        screen.aiAgreed = checks[3]
    }

    /// 네 체크 값, 나이, 이용약관, 개인정보 처리방침, AI 처리 순.
    private static func checks(of screen: AgreementModel) -> [Bool] {
        [screen.ageConfirmed, screen.termsAgreed, screen.privacyAgreed, screen.aiAgreed]
    }
}
