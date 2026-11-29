import Foundation
import Testing

/// 공개 페이지 원본(`site/*.html`)이 필수 항목을 갖췄는지, 앱의 주소와 맞는지 본다(SEO-177에서 `docs/legal/*.md`를 옮김).
/// 문장을 통째로 비교하지 않고 필수 항목만 센다. html은 한 줄에 요소 하나다.
@Suite
struct LegalPagesTests {
    /// 28조의8② 항목 줄(표 행 `<tr><th>항목</th><td>`)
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
    private static let privacyURL = "https://chaekmeokja.jeongseonghun.com/privacy"
    private static let termsURL = "https://chaekmeokja.jeongseonghun.com/terms"
    private static let supportURL = "https://chaekmeokja.jeongseonghun.com/support"
    private static let effectiveDateLine = "<p class=\"muted\">시행일: 2026-11-19</p>"

    /// 옛 주소 조각. 이 파일이 그 글자를 리터럴로 갖지 않게 이어 붙인다.
    private static let oldAddress = "jeongseonghun.com" + "/chaekmeokja"

    /// 공개 페이지 셋
    private static let pageNames = ["privacy.html", "terms.html", "support.html"]
    /// 바뀐 앱 이름(SEO-201)
    private static let newAppName = "인생문장"
    /// 옛 앱 이름. 이 파일이 그 글자를 리터럴로 갖지 않게 이어 붙인다.
    private static let oldAppName = "책" + "먹자"
    /// 페이지가 쓰는 주소(도메인은 그대로, SEO-201)
    private static let siteAddress = "https://chaekmeokja.jeongseonghun.com"

    @Test(
        "SEO-177 V6 (LEGAL-01 V4) privacy.html: <section id=\"ai\"> 1번, 그 안 첫 <h2> 줄에 \"국외 이전\" / AI 절의 받는 자 넷 <h3> 소절마다 28조의8② 항목 행 7개 / 대조군: \"나라\" 행을 뺀 소절 → 검사 함수가 거름 / \"Summary in English\" 1번 / 대조군: terms.html, support.html에 id=\"ai\" 0번"
    )
    func privacyAISectionHasTransferItems() throws {
        let privacy = try Self.page("privacy.html")

        #expect(Self.count(of: "<section id=\"ai\">", in: privacy) == 1)
        #expect(Self.count(of: "id=\"ai\"", in: privacy) == 1)

        let section = try #require(Self.aiSection(in: privacy))
        let heading = try #require(section.first { $0.contains("<h2") })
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
            <h3>받는 곳</h3>
            <table>
            <tr><th>받는 자</th><td>어떤 회사</td></tr>
            <tr><th>나라</th><td>미국</td></tr>
            <tr><th>보내는 것</th><td>문장 글자</td></tr>
            <tr><th>목적</th><td>연관 문장</td></tr>
            <tr><th>시기·방법</th><td>저장할 때. HTTPS</td></tr>
            <tr><th>보유 기간</th><td>처리 직후 삭제</td></tr>
            <tr><th>거부 방법</th><td>아래</td></tr>
            </table>
            """
        let withoutCountry = full.components(separatedBy: "\n")
            .filter { !$0.contains("<tr><th>나라</th>") }
            .joined(separator: "\n")
        #expect(Self.missingItems(in: full).isEmpty)
        #expect(Self.missingItems(in: withoutCountry) == ["나라"])

        #expect(Self.count(of: "Summary in English", in: privacy) == 1)

        // 대조군: 앱이 여는 조각 #ai는 처리방침에만 있다.
        let terms = try Self.page("terms.html")
        let support = try Self.page("support.html")
        #expect(Self.count(of: "id=\"ai\"", in: terms) == 0)
        #expect(Self.count(of: "id=\"ai\"", in: support) == 0)
    }

    @Test(
        "SEO-177 V7 (LEGAL-01 V5) privacy.html: 7일·계정이 있는 동안·인생문장 운영자·이메일·10일·118·1833-6972·사진 파일 각 1번 이상, 시행일: 1번 / 대조군: terms.html에 10일 0번 / 출처 도메인 privacy.claude.com, voyageai.com, developer.apple.com, developers.cloudflare.com 각 1번 이상"
    )
    func privacyHasRequiredFacts() throws {
        let privacy = try Self.page("privacy.html")

        let atLeastOnce = [
            "7일",
            "계정이 있는 동안",
            "인생문장 운영자",
            Self.email,
            "10일",
            "118",
            "1833-6972",
            "사진 파일",
        ]
        for text in atLeastOnce {
            #expect(Self.count(of: text, in: privacy) >= 1, "\(text)")
        }

        #expect(Self.count(of: "시행일:", in: privacy) == 1)

        // 대조군: 같은 셈이 약관에서는 "10일"을 찾지 않는다.
        let terms = try Self.page("terms.html")
        #expect(Self.count(of: "10일", in: terms) == 0)

        for domain in ["privacy.claude.com", "voyageai.com", "developer.apple.com", "developers.cloudflare.com"] {
            #expect(Self.count(of: domain, in: privacy) >= 1, "\(domain)")
        }
    }

    @Test(
        "SEO-177 V8 (LEGAL-02 V6) terms.html: 시행일 1번, 이메일 1번 이상 / support.html: 이메일·처리방침 주소·약관 주소 각 1번 이상 / 세 파일의 시행일 값이 YYYY-MM-DD 또는 숫자 날짜 꼴이고 <p class=\"muted\">시행일: 2026-11-19</p> 1줄 / 대조군: 값이 2026-11인 글 → 검사 함수가 거름"
    )
    func termsAndSupportHaveRequiredFacts() throws {
        let terms = try Self.page("terms.html")
        #expect(Self.count(of: "시행일", in: terms) == 1)
        #expect(Self.count(of: Self.email, in: terms) >= 1)

        let support = try Self.page("support.html")
        for text in [Self.email, Self.privacyURL, Self.termsURL] {
            #expect(Self.count(of: text, in: support) >= 1, "\(text)")
        }

        for name in ["privacy.html", "terms.html", "support.html"] {
            let text = try Self.page(name)
            #expect(Self.hasValidEffectiveDate(text), "\(name)")
            #expect(Self.count(of: Self.effectiveDateLine, in: text) == 1, "\(name)")
        }

        // 대조군: 검사 함수는 자리 값과 완전한 날짜만 통과시킨다.
        #expect(Self.hasValidEffectiveDate("<h1>제목</h1>\n<p class=\"muted\">시행일: YYYY-MM-DD</p>\n"))
        #expect(Self.hasValidEffectiveDate("<h1>제목</h1>\n<p class=\"muted\">시행일: 2026-11-20</p>\n"))
        #expect(!Self.hasValidEffectiveDate("<h1>제목</h1>\n<p class=\"muted\">시행일: 2026-11</p>\n"))
        #expect(!Self.hasValidEffectiveDate("<h1>제목</h1>\n<p>본문만 있음</p>\n"))
    }

    @Test(
        "SEO-177 V9 (LEGAL-04 V8) Info.plist PrivacyURL·TermsURL·SupportURL이 https://chaekmeokja.jeongseonghun.com/privacy·terms·support이고 support.html의 <a href> 처리방침·약관 링크와 같다 / terms.html·support.html에 처리방침 주소#ai 링크 1번 이상"
    )
    func infoPlistLinksMatchSupportPage() throws {
        let privacy = try #require(Bundle.main.object(forInfoDictionaryKey: "PrivacyURL") as? String)
        let terms = try #require(Bundle.main.object(forInfoDictionaryKey: "TermsURL") as? String)
        let support = try #require(Bundle.main.object(forInfoDictionaryKey: "SupportURL") as? String)

        #expect(privacy == Self.privacyURL)
        #expect(terms == Self.termsURL)
        #expect(support == Self.supportURL)

        let page = try Self.page("support.html")
        #expect(Self.count(of: "<a href=\"\(privacy)\">", in: page) >= 1)
        #expect(Self.count(of: "<a href=\"\(terms)\">", in: page) >= 1)

        for name in ["terms.html", "support.html"] {
            let text = try Self.page(name)
            #expect(Self.count(of: "href=\"\(privacy)#ai\"", in: text) >= 1, "\(name)")
        }
    }

    @Test(
        "SEO-177 V10 (LEGAL-04) 옛 주소(jeongseonghun.com 아래 /chaekmeokja 경로)가 ios/·site/·docs/의 글 파일에 0번 / 대조군: 같은 훑기가 새 주소 chaekmeokja.jeongseonghun.com을 ios/와 site/에서 1번 이상 찾고, 옛 주소를 넣은 글에서는 1번 센다"
    )
    func oldAddressIsGone() throws {
        var oldHits: [String] = []
        var newHits: [String: Int] = [:]
        for folder in ["ios", "site", "docs"] {
            for (path, text) in try Self.textFiles(in: folder) {
                if Self.count(of: Self.oldAddress, in: text) > 0 {
                    oldHits.append(path)
                }
                newHits[folder, default: 0] += Self.count(of: "chaekmeokja.jeongseonghun.com", in: text)
            }
        }
        #expect(oldHits.isEmpty, "\(oldHits)")

        // 대조군: 훑기가 실제로 파일을 읽는다(프로젝트 설정과 html의 새 주소를 찾는다).
        #expect(newHits["ios", default: 0] >= 1)
        #expect(newHits["site", default: 0] >= 1)
        #expect(Self.count(of: Self.oldAddress, in: "주소는 https://\(Self.oldAddress)/privacy") == 1)
    }

    @Test(
        "SEO-201 V1 privacy·terms·support.html 각각 → \"책먹자\" 0번, \"인생문장\" 1번 이상, <title> 줄과 <h1> 줄에 \"인생문장\" / 대조군: <title>·<h1>에 책먹자가 든 글 → 같은 셈이 \"책먹자\" 2번, 그 <h1> 줄에 \"인생문장\" 없음"
    )
    func pagesUseNewAppName() throws {
        for name in Self.pageNames {
            let text = try Self.page(name)
            #expect(Self.count(of: Self.oldAppName, in: text) == 0, "\(name)")
            #expect(Self.count(of: Self.newAppName, in: text) >= 1, "\(name)")
            for tag in ["<title", "<h1"] {
                let line = try #require(Self.firstLine(containing: tag, in: text), "\(name) \(tag)")
                #expect(line.contains(Self.newAppName), "\(name) \(tag)")
            }
        }

        // 대조군: 옛 이름이 남은 글이면 같은 셈과 줄 찾기가 잡는다.
        let old = "<title>\(Self.oldAppName) 지원</title>\n<h1>\(Self.oldAppName) 지원</h1>\n"
        #expect(Self.count(of: Self.oldAppName, in: old) == 2)
        let heading = try #require(Self.firstLine(containing: "<h1", in: old))
        #expect(!heading.contains(Self.newAppName))
    }

    @Test(
        "SEO-201 V2 이름만 바꾼 세 페이지 → chaekmeokja@gmail.com이 privacy 2·terms 1·support 1번, https://chaekmeokja.jeongseonghun.com이 privacy 0·terms 1·support 3번, \"인생문장\"이 옛 이름 자리 수만큼 privacy 6·terms 5·support 4번 / 대조군: 도메인을 바꾼 글 → 주소 0번"
    )
    func pagesKeepAddressAndEmail() throws {
        let expected: [(name: String, email: Int, address: Int, appName: Int)] = [
            ("privacy.html", 2, 0, 6),
            ("terms.html", 1, 1, 5),
            ("support.html", 1, 3, 4),
        ]
        for page in expected {
            let text = try Self.page(page.name)
            #expect(Self.count(of: Self.email, in: text) == page.email, "\(page.name)")
            #expect(Self.count(of: Self.siteAddress, in: text) == page.address, "\(page.name)")
            #expect(Self.count(of: Self.newAppName, in: text) == page.appName, "\(page.name)")
        }

        // 대조군: 도메인을 바꾸면 같은 셈이 주소를 찾지 못한다.
        let support = try Self.page("support.html")
        let moved = support.replacingOccurrences(of: "chaekmeokja.jeongseonghun.com", with: "example.com")
        #expect(Self.count(of: Self.siteAddress, in: moved) == 0)
    }

    // MARK: - 문장 감상 (SEO-215)

    /// 감상을 더할 처리방침 절의 `<h2>` 글
    private static let collectionHeading = "1. 모으는 개인정보와 목적"
    private static let retentionHeading = "2. 보유 기간과 파기"

    /// 수집 항목 행에 모두 있어야 할 낱말(문장 감상: 울림 단계, 고른 감정, 한 줄 감상)
    private static let feelingItems = ["문장 감상", "울림", "감정", "한 줄 감상"]

    @Test(
        "SEO-215 V1 privacy.html 1절 표 → \"문장 감상\"·\"울림\"·\"감정\"·\"한 줄 감상\"이 모두 든 <tr> 행 1개, 그 행에 <td> 3칸(항목·언제·목적) / 대조군: 한 줄 감상이 빠진 행만 있는 표 → 0개 / terms·support.html에 \"한 줄 감상\" 0번"
    )
    func privacyCollectsFeeling() throws {
        let privacy = try Self.page("privacy.html")
        let section = try #require(Self.privacySection(headed: Self.collectionHeading, in: privacy))

        let rows = Self.feelingRows(in: section)
        #expect(rows.count == 1, "\(rows)")
        for row in rows {
            #expect(Self.count(of: "<td>", in: row) == 3, "\(row)")
        }

        // 대조군: 감상 낱말이 하나라도 빠진 행은 거르고, 다 든 행만 센다.
        let table = [
            "<tr><td>책 정보(제목, 저자, 표지), 책 사진, 남긴 해보기</td><td>앱을 쓸 때</td><td>문장 정리</td></tr>",
            "<tr><td>문장 감상(울림 단계, 고른 감정)</td><td>앱을 쓸 때</td><td>문장 다시 보기</td></tr>",
        ]
        #expect(Self.feelingRows(in: table).isEmpty)
        let withFeeling =
            table + ["<tr><td>문장 감상(울림 단계, 고른 감정, 한 줄 감상)</td><td>앱을 쓸 때</td><td>문장 다시 보기</td></tr>"]
        #expect(Self.feelingRows(in: withFeeling).count == 1)

        // 대조군: 약관·지원 페이지는 바꾸지 않는다.
        for name in ["terms.html", "support.html"] {
            let text = try Self.page(name)
            #expect(Self.count(of: "한 줄 감상", in: text) == 0, "\(name)")
        }
    }

    @Test(
        "SEO-215 V2 privacy.html 2절 → \"감상\"이 든 <li>에 \"지운 문장\"(또는 \"문장을 지우면\")과 \"보이지 않\", \"감상\"이 든 <li>에 \"7일\"과 \"계정을 지우면\" 뒤 \"지웁\"(또는 \"지워\") / 대조군: 감상 없는 지금 2절, 지운 문장의 감상을 바로 지운다는 글 → 검사 함수가 거름"
    )
    func privacyRetentionCoversFeeling() throws {
        let privacy = try Self.page("privacy.html")
        let section = try #require(Self.privacySection(headed: Self.retentionHeading, in: privacy))

        #expect(Self.feelingHiddenWithSentence(in: section))
        #expect(Self.feelingDeletedWithAccount(in: section))

        // 대조군: 감상을 말하지 않는 지금 2절의 두 줄은 거른다.
        let before = [
            "<li>그 밖의 정보: 계정이 있는 동안 보관합니다. 이용자가 지운 문장과 해보기는 바로 보이지 않게 합니다.</li>",
            "<li>계정을 지우면 바로 로그인이 끊기고, 7일 안에 모든 정보를 완전히 지웁니다. 지운 정보는 되살릴 수 없습니다.</li>",
        ]
        #expect(!Self.feelingHiddenWithSentence(in: before))
        #expect(!Self.feelingDeletedWithAccount(in: before))

        // 대조군: 문장을 지우면 감상을 바로 지운다거나, 계정 삭제의 7일을 빼면 실제 동작과 다르다.
        let wrong = [
            "<li>문장 감상: 문장을 지우면 감상도 바로 지웁니다.</li>",
            "<li>문장 감상은 계정을 지우면 바로 지웁니다.</li>",
        ]
        #expect(!Self.feelingHiddenWithSentence(in: wrong))
        #expect(!Self.feelingDeletedWithAccount(in: wrong))

        let right = [
            "<li>문장 감상: 계정이 있는 동안 보관합니다. 문장을 지우면 그 감상도 보이지 않게 하고, 계정을 지우면 7일 안에 지웁니다.</li>"
        ]
        #expect(Self.feelingHiddenWithSentence(in: right))
        #expect(Self.feelingDeletedWithAccount(in: right))
    }

    // MARK: - 페이지 읽기

    private static var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
            .deletingLastPathComponent()  // 저장소 루트
    }

    /// `site/` 아래 페이지 하나
    private static func page(_ name: String) throws -> String {
        try String(contentsOf: repoRoot.appendingPathComponent("site/\(name)"), encoding: .utf8)
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    /// `needle`이 든 첫 줄
    private static func firstLine(containing needle: String, in text: String) -> String? {
        text.components(separatedBy: "\n").first { $0.contains(needle) }
    }

    /// 저장소 루트 기준 폴더 아래 UTF-8로 읽히는 파일(경로, 글). 숨은 폴더와 빌드 결과(`build`, `DerivedData`)는 뺀다.
    private static func textFiles(in folder: String) throws -> [(String, String)] {
        let base = repoRoot.appendingPathComponent(folder)
        let enumerator = try #require(
            FileManager.default.enumerator(
                at: base,
                includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            )
        )
        var result: [(String, String)] = []
        for case let url as URL in enumerator {
            let values = try url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
            if values.isDirectory == true {
                if ["build", "DerivedData", ".build"].contains(url.lastPathComponent) {
                    enumerator.skipDescendants()
                }
                continue
            }
            if (values.fileSize ?? 0) > 5_000_000 { continue }
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            result.append((url.path, text))
        }
        return result
    }

    // MARK: - 절과 소절

    /// `<section id="ai">` 줄 다음부터 첫 `</section>` 줄 전까지의 줄.
    private static func aiSection(in text: String) -> [String]? {
        let lines = text.components(separatedBy: "\n")
        guard let start = lines.firstIndex(where: { $0.contains("<section id=\"ai\">") }) else { return nil }
        let end = lines[(start + 1)...].firstIndex(where: { $0.contains("</section>") }) ?? lines.endIndex
        return Array(lines[(start + 1)..<end])
    }

    /// `<h3` 줄마다 나눈 소절 글. 제목 줄을 포함한다.
    private static func subsections(of lines: [String]) -> [String] {
        var result: [[String]] = []
        for line in lines {
            if line.contains("<h3") {
                result.append([line])
            } else if !result.isEmpty {
                result[result.count - 1].append(line)
            }
        }
        return result.map { $0.joined(separator: "\n") }
    }

    /// 소절의 `<tr><th>받는 자</th><td>` 행
    private static func recipientRow(of subsection: String) -> String? {
        subsection.components(separatedBy: "\n").first { $0.contains("<tr><th>받는 자</th><td>") }
    }

    /// 소절에 표 행(`<tr><th>항목</th><td>`)이 없는 28조의8② 항목들. 순서는 `transferItems` 그대로.
    private static func missingItems(in subsection: String) -> [String] {
        let lines = subsection.components(separatedBy: "\n")
        return transferItems.filter { item in
            !lines.contains { $0.contains("<tr><th>\(item)</th><td>") }
        }
    }

    // MARK: - 시행일

    /// "시행일:" 줄이 하나이고 값(다음 `<` 전까지)이 자리 값 `YYYY-MM-DD`이거나 `\d{4}-\d{2}-\d{2}` 꼴이면 참.
    private static func hasValidEffectiveDate(_ text: String) -> Bool {
        let lines = text.components(separatedBy: "\n").filter { $0.contains("시행일:") }
        guard lines.count == 1, let line = lines.first,
            let marker = line.range(of: "시행일:")
        else { return false }
        let rest = line[marker.upperBound...]
        let raw = rest.firstIndex(of: "<").map { rest[..<$0] } ?? rest
        let value = raw.trimmingCharacters(in: .whitespaces)
        if value == "YYYY-MM-DD" { return true }
        return value.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil
    }

    // MARK: - 처리방침 절과 감상

    /// 처리방침을 `<section` 줄부터 `</section>` 줄까지 절마다 나눈 (이름, 줄). 이름은 절의 첫 `<h2>` 글이고 없으면 "소개".
    /// 절 밖 줄(머리, 머리말, 닫는 태그)은 "바깥" 하나로 모아 맨 앞에 둔다.
    private static func privacyParts(_ text: String) -> [(name: String, lines: [String])] {
        var outside: [String] = []
        var sections: [[String]] = []
        var current: [String]?
        for line in text.components(separatedBy: "\n") {
            if var open = current {
                open.append(line)
                if line.contains("</section>") {
                    sections.append(open)
                    current = nil
                } else {
                    current = open
                }
            } else if line.contains("<section") {
                if line.contains("</section>") {
                    sections.append([line])
                } else {
                    current = [line]
                }
            } else {
                outside.append(line)
            }
        }
        if let open = current { sections.append(open) }
        return [("바깥", outside)] + sections.map { (h2Text(of: $0) ?? "소개", $0) }
    }

    /// 줄들 가운데 첫 `<h2>`의 글
    private static func h2Text(of lines: [String]) -> String? {
        for line in lines {
            guard let start = line.range(of: "<h2>") else { continue }
            let rest = line[start.upperBound...]
            let end = rest.range(of: "</h2>")?.lowerBound ?? rest.endIndex
            return String(rest[..<end])
        }
        return nil
    }

    /// `<h2>` 글이 `heading`인 처리방침 절의 줄
    private static func privacySection(headed heading: String, in text: String) -> [String]? {
        privacyParts(text).first { $0.name == heading }?.lines
    }

    /// `feelingItems`가 모두 든 `<tr>` 줄
    private static func feelingRows(in lines: [String]) -> [String] {
        lines.filter { line in
            line.contains("<tr>") && feelingItems.allSatisfy { line.contains($0) }
        }
    }

    /// "감상"이 든 `<li>` 줄
    private static func feelingListItems(in lines: [String]) -> [String] {
        lines.filter { $0.contains("<li") && $0.contains("감상") }
    }

    /// 지운 문장의 감상이 보이지 않는다고 쓴 `<li>`가 있으면 참
    private static func feelingHiddenWithSentence(in lines: [String]) -> Bool {
        feelingListItems(in: lines).contains { line in
            (line.contains("지운 문장") || line.contains("문장을 지우면")) && line.contains("보이지 않")
        }
    }

    /// 계정을 지우면 7일 안에 감상을 지운다고 쓴 `<li>`가 있으면 참
    private static func feelingDeletedWithAccount(in lines: [String]) -> Bool {
        feelingListItems(in: lines).contains { line in
            guard line.contains("7일"), let account = line.range(of: "계정을 지우면") else { return false }
            let rest = line[account.upperBound...]
            return rest.contains("지웁") || rest.contains("지워")
        }
    }
}
