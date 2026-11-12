import Foundation
import Testing

@Suite
struct EditFlowDocTests {
    @Test("MY-05 V18 말투 절에 고치기 시트 줄 1번 이상 / screens.md에 탭해서 고치기 0번, 해보기 고치기 1번 이상")
    func docsDescribeEditSheet() throws {
        let designSystem = try Self.document("docs/design/design-system.md")
        let toneLines = Self.section(titled: "## 말투", in: designSystem)
        try #require(!toneLines.isEmpty, "말투 절을 찾지 못했다")
        #expect(toneLines.filter { $0.contains("고치기 시트") }.count >= 1)

        let screens = try Self.document("docs/common/screens.md")
        #expect(Self.count(of: "탭해서 고치기", in: screens) == 0)
        #expect(Self.count(of: "해보기 고치기", in: screens) >= 1)
    }

    // MARK: - 문서 읽기

    /// 저장소 루트(`ios/`의 부모) 기준 경로의 문서.
    private static func document(_ path: String) throws -> String {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
            .deletingLastPathComponent()  // 저장소 루트
        return try String(contentsOf: repoRoot.appendingPathComponent(path), encoding: .utf8)
    }

    /// `heading` 줄부터 다음 `## `로 시작하는 줄 전까지(제목 줄 포함).
    private static func section(titled heading: String, in text: String) -> [String] {
        let lines = text.components(separatedBy: .newlines)
        guard let start = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == heading }) else {
            return []
        }
        var result = [lines[start]]
        for line in lines[(start + 1)...] {
            if line.hasPrefix("## ") { break }
            result.append(line)
        }
        return result
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
