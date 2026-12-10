import Foundation
import Testing

/// 공개 페이지 원본 `site/`를 Vercel 설정이 내보내는지 본다.
@Suite
struct LegalSiteRepoTests {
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
}
