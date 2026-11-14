import Foundation
import Testing

@testable import Chaekmeokja

/// 동의 화면 AI 처리 "보기"가 처리방침의 AI 절(`PrivacyURL#ai`)을 여는지 본다.
@Suite
@MainActor
struct AgreementAIAnchorTests {
    @Test(
        "AUTH-05 V1 openAIProcessing() → 연 주소 1개, scheme·host·path가 Info.plist PrivacyURL과 같고 fragment \"ai\" / 대조군: openPrivacy() → PrivacyURL과 같고 fragment nil / 두 번 모두 네 체크 값은 그대로(켜짐·꺼짐 섞은 상태)"
    )
    func aiViewOpensPrivacyAISection() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = AgreementHarness(defaults: storage.defaults)
        let screen = await harness.openToAgreement()
        try #require(harness.model.state == .agreement)

        let privacyValue = try #require(Bundle.main.object(forInfoDictionaryKey: "PrivacyURL") as? String)
        let privacy = try #require(URL(string: privacyValue))

        // 켜진 것과 꺼진 것을 섞어 어느 쪽으로도 바뀌지 않는지 본다.
        let mixed = [true, false, true, false]
        Self.set(screen, mixed)

        // AI 처리 보기
        screen.openAIProcessing()
        #expect(harness.urlOpener.openedURLs.count == 1)
        let opened = try #require(harness.urlOpener.openedURLs.first)
        #expect(opened.scheme == privacy.scheme)
        #expect(opened.host() == privacy.host())
        #expect(opened.path() == privacy.path())
        #expect(opened.fragment() == "ai")
        #expect(Self.checks(of: screen) == mixed)

        // 대조군: 개인정보 처리방침 보기
        screen.openPrivacy()
        #expect(harness.urlOpener.openedURLs.count == 2)
        let second = try #require(harness.urlOpener.openedURLs.last)
        #expect(second == privacy)
        #expect(second.fragment() == nil)
        #expect(Self.checks(of: screen) == mixed)
    }

    @Test(
        "AUTH-05 V2 PrivacyURL이 이미 조각을 가진 번들(https://example.com/p#top)에서 openAIProcessing() → fragment \"ai\", 주소에 #가 1개 / PrivacyURL 키가 없는 번들 → 연 주소 0개"
    )
    func aiURLReplacesFragmentAndNeedsKey() throws {
        // 조각을 가진 PrivacyURL을 넣은 번들
        let bundleURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("AgreementAIAnchor-\(UUID().uuidString).bundle")
        try FileManager.default.createDirectory(at: bundleURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: bundleURL) }
        let info: [String: Any] = [
            "CFBundleIdentifier": "test.agreement-ai-anchor.\(UUID().uuidString)",
            "CFBundlePackageType": "BNDL",
            "PrivacyURL": "https://example.com/p#top",
        ]
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try plist.write(to: bundleURL.appendingPathComponent("Info.plist"))
        let withFragment = try #require(Bundle(url: bundleURL))
        try #require(
            withFragment.object(forInfoDictionaryKey: "PrivacyURL") as? String == "https://example.com/p#top")

        let ai = try #require(AppLinks.privacyAIURL(in: withFragment))
        #expect(ai.fragment() == "ai")
        #expect(ai.absoluteString.filter { $0 == "#" }.count == 1)
        #expect(ai.host() == "example.com")
        #expect(ai.path() == "/p")

        // 같은 갈아 끼우기를 주소로 바로 본다.
        let base = try #require(URL(string: "https://example.com/p#top"))
        let replaced = AppLinks.url(base, fragment: "ai")
        #expect(replaced.fragment() == "ai")
        #expect(replaced.absoluteString.filter { $0 == "#" }.count == 1)

        // PrivacyURL 키가 없는 번들(테스트 번들) → 열 주소 없음
        let keyless = Bundle(for: AgreementAIAnchorBundleMarker.self)
        try #require(keyless.object(forInfoDictionaryKey: "PrivacyURL") == nil)
        #expect(AppLinks.privacyAIURL(in: keyless) == nil)
    }

    // MARK: - 도우미

    private static func set(_ screen: AgreementModel, _ checks: [Bool]) {
        screen.ageConfirmed = checks[0]
        screen.termsAgreed = checks[1]
        screen.privacyAgreed = checks[2]
        screen.aiAgreed = checks[3]
    }

    private static func checks(of screen: AgreementModel) -> [Bool] {
        [screen.ageConfirmed, screen.termsAgreed, screen.privacyAgreed, screen.aiAgreed]
    }
}

/// 테스트 번들을 찾는 표지. 테스트 번들 Info.plist에는 PrivacyURL이 없다.
private final class AgreementAIAnchorBundleMarker {}
