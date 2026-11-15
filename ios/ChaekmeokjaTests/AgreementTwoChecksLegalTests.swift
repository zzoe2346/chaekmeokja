import Foundation
import Testing

/// 약관·처리방침 원본(`docs/legal/*.md`)에 14세 가입 제한과 가입 화면 AI 처리 동의 문장이 없는지 본다
/// (`2026-11-16-user-agreement-two-checks`).
@Suite
struct AgreementTwoChecksLegalTests {
    @Test(
        "AUTH-04 V19 terms.md, privacy.md에 \"14세\" 0번 / privacy.md에 \"AI 처리에 동의해요\" 0번, <a id=\"ai\"></a> 1번, \"AI 처리는 앱의 핵심 기능이라, 거부하면 앱을 쓸 수 없습니다\" 1번 / 대조군: privacy.md의 \"### Anthropic\", \"### Voyage AI\" 소절은 1번씩 그대로"
    )
    func legalPagesDropAgeAndAIConsent() throws {
        let terms = try Self.page("terms.md")
        let privacy = try Self.page("privacy.md")

        #expect(Self.count(of: "14세", in: terms) == 0)
        #expect(Self.count(of: "14세", in: privacy) == 0)

        #expect(Self.count(of: "AI 처리에 동의해요", in: privacy) == 0)
        #expect(Self.count(of: "<a id=\"ai\"></a>", in: privacy) == 1)
        #expect(Self.count(of: "AI 처리는 앱의 핵심 기능이라, 거부하면 앱을 쓸 수 없습니다", in: privacy) == 1)

        // 대조군: 업체별 처리위탁·국외 이전 소절은 그대로 남는다.
        #expect(Self.count(of: "### Anthropic", in: privacy) == 1)
        #expect(Self.count(of: "### Voyage AI", in: privacy) == 1)
    }

    // MARK: - 페이지 읽기

    private static var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
            .deletingLastPathComponent()  // 저장소 루트
    }

    /// `docs/legal/` 아래 페이지 하나
    private static func page(_ name: String) throws -> String {
        try String(contentsOf: repoRoot.appendingPathComponent("docs/legal/\(name)"), encoding: .utf8)
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
