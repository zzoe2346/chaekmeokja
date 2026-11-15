import Foundation
import Testing

/// 사이트에 올리는 페이지 원본(`docs/legal/*.md`)이 필수 항목을 갖췄는지, 앱의 주소와 맞는지 본다.
/// 문장을 통째로 비교하지 않고 필수 항목만 센다(spec Decisions).
@Suite
struct LegalPagesTests {
    /// 28조의8② 항목 줄(표 행 `| 항목 |`)
    private static let transferItems = [
        "받는 자",
        "나라",
        "보내는 것",
        "목적",
        "시기·방법",
        "보유 기간",
        "거부 방법",
    ]

    private static let recipients = [
        "Anthropic PBC",
        "Voyage AI Innovations, Inc.",
        "Apple Inc.",
        "Cloudflare, Inc.",
    ]

    private static let email = "chaekmeokja@gmail.com"
    private static let privacyURL = "https://jeongseonghun.com/chaekmeokja/privacy"
    private static let termsURL = "https://jeongseonghun.com/chaekmeokja/terms"
    private static let supportURL = "https://jeongseonghun.com/chaekmeokja/support"

    @Test(
        "LEGAL-01 V4 privacy.md: <a id=\"ai\"></a> 1번, 그 뒤 첫 ## 제목에 \"국외 이전\" / AI 절의 받는 자 넷 소절마다 28조의8② 항목 7개 / 대조군: \"나라\"를 뺀 소절 → 검사 함수가 거름 / \"Summary in English\" 1번 / 대조군: terms.md, support.md에 id=\"ai\" 0번"
    )
    func privacyAISectionHasTransferItems() throws {
        let privacy = try Self.page("privacy.md")

        #expect(Self.count(of: "<a id=\"ai\"></a>", in: privacy) == 1)

        let section = try #require(Self.aiSection(in: privacy))
        let heading = try #require(section.first)
        #expect(heading.hasPrefix("## "))
        #expect(heading.contains("국외 이전"))

        let subsections = Self.subsections(of: section)
        for recipient in Self.recipients {
            let matched = subsections.filter { Self.recipientRow(of: $0)?.contains(recipient) == true }
            #expect(matched.count == 1, "\(recipient)")
            for subsection in matched {
                #expect(Self.missingItems(in: subsection).isEmpty, "\(recipient)")
            }
        }

        // 대조군: 검사 함수는 항목이 다 있는 소절은 통과시키고, "나라"가 빠진 소절은 거른다.
        let full = """
            ### 받는 곳
            | 항목 | 내용 |
            | --- | --- |
            | 받는 자 | 어떤 회사 |
            | 나라 | 미국 |
            | 보내는 것 | 문장 글자 |
            | 목적 | 연관 문장 |
            | 시기·방법 | 저장할 때. HTTPS |
            | 보유 기간 | 처리 직후 삭제 |
            | 거부 방법 | 아래 |
            """
        let withoutCountry = full.components(separatedBy: "\n")
            .filter { !$0.hasPrefix("| 나라 |") }
            .joined(separator: "\n")
        #expect(Self.missingItems(in: full).isEmpty)
        #expect(Self.missingItems(in: withoutCountry) == ["나라"])

        #expect(Self.count(of: "Summary in English", in: privacy) == 1)

        // 대조군: 앱이 여는 조각 #ai는 처리방침에만 있다.
        let terms = try Self.page("terms.md")
        let support = try Self.page("support.md")
        #expect(Self.count(of: "id=\"ai\"", in: terms) == 0)
        #expect(Self.count(of: "id=\"ai\"", in: support) == 0)
    }

    @Test(
        "LEGAL-01 V5 privacy.md: 7일·계정이 있는 동안·책먹자 운영자·이메일·10일·118·1833-6972·사진 파일 각 1번 이상, 법률 자문·시행일: 각 1번 / 대조군: terms.md에 10일 0번 / 출처 도메인 privacy.claude.com, voyageai.com, developer.apple.com, developers.cloudflare.com 각 1번 이상"
    )
    func privacyHasRequiredFacts() throws {
        let privacy = try Self.page("privacy.md")

        let atLeastOnce = [
            "7일",
            "계정이 있는 동안",
            "책먹자 운영자",
            Self.email,
            "10일",
            "118",
            "1833-6972",
            "사진 파일",
        ]
        for text in atLeastOnce {
            #expect(Self.count(of: text, in: privacy) >= 1, "\(text)")
        }

        #expect(Self.count(of: "법률 자문", in: privacy) == 1)
        #expect(Self.count(of: "시행일:", in: privacy) == 1)

        // 대조군: 같은 셈이 약관에서는 "10일"을 찾지 않는다.
        let terms = try Self.page("terms.md")
        #expect(Self.count(of: "10일", in: terms) == 0)

        for domain in ["privacy.claude.com", "voyageai.com", "developer.apple.com", "developers.cloudflare.com"] {
            #expect(Self.count(of: domain, in: privacy) >= 1, "\(domain)")
        }
    }

    @Test(
        "LEGAL-02 V6 terms.md: 시행일·법률 자문 각 1번, 이메일 1번 이상 / support.md: 이메일·처리방침 주소·약관 주소 각 1번 이상 / 세 파일의 시행일 값이 YYYY-MM-DD 또는 숫자 날짜 꼴 / 대조군: 값이 2026-11인 글 → 검사 함수가 거름"
    )
    func termsAndSupportHaveRequiredFacts() throws {
        let terms = try Self.page("terms.md")
        #expect(Self.count(of: "시행일", in: terms) == 1)
        #expect(Self.count(of: "법률 자문", in: terms) == 1)
        #expect(Self.count(of: Self.email, in: terms) >= 1)

        let support = try Self.page("support.md")
        for text in [Self.email, Self.privacyURL, Self.termsURL] {
            #expect(Self.count(of: text, in: support) >= 1, "\(text)")
        }

        for name in ["privacy.md", "terms.md", "support.md"] {
            let text = try Self.page(name)
            #expect(Self.hasValidEffectiveDate(text), "\(name)")
        }

        // 대조군: 검사 함수는 자리 값과 완전한 날짜만 통과시킨다.
        #expect(Self.hasValidEffectiveDate("# 제목\n\n- 시행일: YYYY-MM-DD\n"))
        #expect(Self.hasValidEffectiveDate("# 제목\n\n- 시행일: 2026-11-20\n"))
        #expect(!Self.hasValidEffectiveDate("# 제목\n\n- 시행일: 2026-11\n"))
        #expect(!Self.hasValidEffectiveDate("# 제목\n\n본문만 있음\n"))
    }

    @Test(
        "LEGAL-04 V8 Info.plist PrivacyURL·TermsURL·SupportURL이 jeongseonghun.com/chaekmeokja/privacy·terms·support이고 support.md의 처리방침·약관 링크와 같다"
    )
    func infoPlistLinksMatchSupportPage() throws {
        let privacy = try #require(Bundle.main.object(forInfoDictionaryKey: "PrivacyURL") as? String)
        let terms = try #require(Bundle.main.object(forInfoDictionaryKey: "TermsURL") as? String)
        let support = try #require(Bundle.main.object(forInfoDictionaryKey: "SupportURL") as? String)

        #expect(privacy == Self.privacyURL)
        #expect(terms == Self.termsURL)
        #expect(support == Self.supportURL)

        let page = try Self.page("support.md")
        #expect(Self.count(of: "](\(privacy))", in: page) >= 1)
        #expect(Self.count(of: "](\(terms))", in: page) >= 1)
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

    // MARK: - 절과 소절

    /// `<a id="ai"></a>` 다음 첫 `## ` 제목부터 다음 `## ` 제목 전까지의 줄. 첫 줄이 그 제목이다.
    private static func aiSection(in text: String) -> [String]? {
        let lines = text.components(separatedBy: "\n")
        guard let anchor = lines.firstIndex(where: { $0.contains("<a id=\"ai\"></a>") }) else { return nil }
        guard let start = lines[(anchor + 1)...].firstIndex(where: { $0.hasPrefix("## ") }) else { return nil }
        let end = lines[(start + 1)...].firstIndex(where: { $0.hasPrefix("## ") }) ?? lines.endIndex
        return Array(lines[start..<end])
    }

    /// `### ` 제목마다 나눈 소절 글. 제목 줄을 포함한다.
    private static func subsections(of lines: [String]) -> [String] {
        var result: [[String]] = []
        for line in lines {
            if line.hasPrefix("### ") {
                result.append([line])
            } else if !result.isEmpty {
                result[result.count - 1].append(line)
            }
        }
        return result.map { $0.joined(separator: "\n") }
    }

    /// 소절의 `| 받는 자 |` 행
    private static func recipientRow(of subsection: String) -> String? {
        subsection.components(separatedBy: "\n").first { $0.hasPrefix("| 받는 자 |") }
    }

    /// 소절에 표 행(`| 항목 |`)이 없는 28조의8② 항목들. 순서는 `transferItems` 그대로.
    private static func missingItems(in subsection: String) -> [String] {
        let lines = subsection.components(separatedBy: "\n")
        return transferItems.filter { item in
            !lines.contains { $0.hasPrefix("| \(item) |") }
        }
    }

    // MARK: - 시행일

    /// "시행일:" 줄이 하나이고 값이 자리 값 `YYYY-MM-DD`이거나 `\d{4}-\d{2}-\d{2}` 꼴이면 참.
    private static func hasValidEffectiveDate(_ text: String) -> Bool {
        let lines = text.components(separatedBy: "\n").filter { $0.contains("시행일:") }
        guard lines.count == 1, let line = lines.first,
            let marker = line.range(of: "시행일:")
        else { return false }
        let value = line[marker.upperBound...].trimmingCharacters(in: .whitespaces)
        if value == "YYYY-MM-DD" { return true }
        return value.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil
    }
}
