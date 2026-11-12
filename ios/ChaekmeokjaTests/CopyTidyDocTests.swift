import Foundation
import Testing

@Suite
struct CopyTidyDocTests {
    @Test(
        "MY-05 V19 말투 절에 다시 해 주세요·하고 있어요·마침표·건너뛰기 줄 각 1번 이상, design-system.md에 넘기기·전체 보기·계정 삭제 0번 / screens.md에 계정 삭제·밀어서 삭제·넘기기 0번, 계정 지우기 1번 이상. 대조군: v2-DeleteReason 1번"
    )
    func docsDescribeTidyWording() throws {
        let designSystem = try Self.document("docs/design/design-system.md")
        let toneLines = Self.section(titled: "## 말투", in: designSystem)
        try #require(!toneLines.isEmpty, "말투 절을 찾지 못했다")
        #expect(toneLines.filter { $0.contains("다시 해 주세요") }.count >= 1)
        #expect(toneLines.filter { $0.contains("하고 있어요") }.count >= 1)
        #expect(toneLines.filter { $0.contains("마침표") }.count >= 1)
        #expect(toneLines.filter { $0.contains("건너뛰기") }.count >= 1)
        #expect(Self.count(of: "넘기기", in: designSystem) == 0)
        #expect(Self.count(of: "전체 보기", in: designSystem) == 0)
        #expect(Self.count(of: "계정 삭제", in: designSystem) == 0)

        let screens = try Self.document("docs/common/screens.md")
        #expect(Self.count(of: "계정 삭제", in: screens) == 0)
        #expect(Self.count(of: "밀어서 삭제", in: screens) == 0)
        #expect(Self.count(of: "넘기기", in: screens) == 0)
        #expect(Self.count(of: "계정 지우기", in: screens) >= 1)
        // 대조군: 계정 지우기 사유 화면 이름은 그대로 하나 있다.
        #expect(Self.count(of: "v2-DeleteReason", in: screens) == 1)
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
