import Foundation
import Testing

/// 공개 페이지 원본이 `site/`로 옮겨 간 것을 저장소 문서와 Vercel 설정에서 본다(SEO-177).
@Suite
struct LegalSiteRepoTests {
    @Test(
        "SEO-177 V11 docs/README.md에 site/ 1번 이상, `legal/`·docs/legal 0번 / CLAUDE.md 저장소 지도에 | `site/` | 행 1개, CLAUDE.md에 docs/legal 0번 / docs/legal 폴더 없음 / 대조군: 지도에 | `docs/` | 행, docs/README.md에 `decisions/` 그대로"
    )
    func docsMapListsSiteFolder() throws {
        let docsReadme = try Self.read("docs/README.md")
        #expect(Self.count(of: "site/", in: docsReadme) >= 1)
        #expect(Self.count(of: "`legal/`", in: docsReadme) == 0)
        #expect(Self.count(of: "docs/legal", in: docsReadme) == 0)

        let claude = try Self.read("CLAUDE.md")
        let map = try #require(Self.section("## 저장소 지도", in: claude))
        #expect(map.filter { $0.hasPrefix("| `site/` |") }.count == 1)
        #expect(Self.count(of: "docs/legal", in: claude) == 0)

        let legalPath = Self.repoRoot.appendingPathComponent("docs/legal").path
        #expect(!FileManager.default.fileExists(atPath: legalPath))

        // 대조군: 같은 읽기가 있는 행과 폴더는 찾는다.
        #expect(map.filter { $0.hasPrefix("| `docs/` |") }.count == 1)
        #expect(Self.count(of: "`decisions/`", in: docsReadme) >= 1)
        let decisionsPath = Self.repoRoot.appendingPathComponent("docs/decisions").path
        #expect(FileManager.default.fileExists(atPath: decisionsPath))
    }

    @Test(
        "SEO-177 V12 저장소 루트 vercel.json → outputDirectory \"site\", cleanUrls true, ignoreCommand \"git diff --quiet HEAD^ HEAD -- site/ vercel.json\""
    )
    func vercelConfigServesSiteFolder() throws {
        let data = try Data(contentsOf: Self.repoRoot.appendingPathComponent("vercel.json"))
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])

        #expect(json["outputDirectory"] as? String == "site")
        #expect(json["cleanUrls"] as? Bool == true)
        #expect(json["ignoreCommand"] as? String == "git diff --quiet HEAD^ HEAD -- site/ vercel.json")
    }

    // MARK: - 읽기

    private static var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
            .deletingLastPathComponent()  // 저장소 루트
    }

    private static func read(_ path: String) throws -> String {
        try String(contentsOf: repoRoot.appendingPathComponent(path), encoding: .utf8)
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    /// `heading` 줄 다음부터 다음 `## ` 제목 전까지의 줄.
    private static func section(_ heading: String, in text: String) -> [String]? {
        let lines = text.components(separatedBy: "\n")
        guard let start = lines.firstIndex(of: heading) else { return nil }
        let end = lines[(start + 1)...].firstIndex(where: { $0.hasPrefix("## ") }) ?? lines.endIndex
        return Array(lines[(start + 1)..<end])
    }
}
