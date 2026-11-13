import Foundation
import Testing

@Suite
struct DSComponentsDocTests {
    @Test(
        "IOS-24 V19 design-system.md에 ### StatusChip 1번, dsSecondary(onSurface: true) 1번 이상, disabledSecondaries 1번 이상 / Liquid Glass 절의 다음 사진 줄에 glassProminent 0번"
    )
    func designSystemDescribesComponents() throws {
        let designSystem = try Self.document("docs/design/design-system.md")
        #expect(Self.count(of: "### StatusChip", in: designSystem) == 1)
        #expect(Self.count(of: "dsSecondary(onSurface: true)", in: designSystem) >= 1)
        #expect(Self.count(of: "disabledSecondaries", in: designSystem) >= 1)

        let glassLines = Self.section(containing: "Liquid Glass", in: designSystem)
        try #require(!glassLines.isEmpty, "Liquid Glass 절을 찾지 못했다")
        let nextPhotoLines = glassLines.filter { $0.contains("다음 사진") }
        #expect(nextPhotoLines.filter { $0.contains("glassProminent") }.count == 0)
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

    /// `## `로 시작하고 `keyword`가 든 줄부터 다음 `## `로 시작하는 줄 전까지(제목 줄 포함).
    private static func section(containing keyword: String, in text: String) -> [String] {
        let lines = text.components(separatedBy: .newlines)
        guard let start = lines.firstIndex(where: { $0.hasPrefix("## ") && $0.contains(keyword) }) else {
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
