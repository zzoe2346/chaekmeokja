import Foundation
import Testing

/// 디자인 문서가 되짚어 보기 고르기·나누기·잇기의 지금 동작과 움직임 규칙을 적는지 본다
/// (`2026-11-17-ios-review-motion` IOS-32).
@Suite
struct ReviewMotionDocTests {
    @Test(
        "IOS-32 V13 design-system.md의 ### SelectRow부터 다음 ### 까지에 다시 잇기 1번 이상, 여기서 나누기·다시 합치기·나눴어요 0번, checkmark.circle.fill 1번 이상. 대조군: 문서 전체에 ### SelectRow 1번"
    )
    func selectRowDescribesCutAndJoin() throws {
        let designSystem = try Self.document("docs/design/design-system.md")
        // 대조군: SelectRow 절은 하나뿐이다.
        let selectRowHeadings = designSystem.components(separatedBy: .newlines).filter {
            $0.trimmingCharacters(in: .whitespaces) == "### SelectRow"
        }
        #expect(selectRowHeadings.count == 1)

        let selectRow = Self.subsection(titled: "### SelectRow", in: designSystem)
        try #require(!selectRow.isEmpty, "SelectRow 절을 찾지 못했다")
        let text = selectRow.joined(separator: "\n")
        #expect(Self.count(of: "다시 잇기", in: text) >= 1)
        #expect(Self.count(of: "여기서 나누기", in: text) == 0)
        #expect(Self.count(of: "다시 합치기", in: text) == 0)
        #expect(Self.count(of: "나눴어요", in: text) == 0)
        #expect(Self.count(of: "checkmark.circle.fill", in: text) >= 1)
    }

    @Test(
        "IOS-32 V14 design-system.md에 ## 움직임 1번, 그 절에 0.4·0.08·동작 줄이기·matchedGeometryEffect 각 1번 이상. 대조군: ## 컴포넌트가 ## 움직임보다 뒤"
    )
    func designSystemHasMotionRules() throws {
        let designSystem = try Self.document("docs/design/design-system.md")
        let lines = designSystem.components(separatedBy: .newlines)
        let motionIndices = lines.indices.filter {
            lines[$0].trimmingCharacters(in: .whitespaces) == "## 움직임"
        }
        #expect(motionIndices.count == 1)

        let motion = Self.section(titled: "## 움직임", in: designSystem)
        try #require(!motion.isEmpty, "움직임 절을 찾지 못했다")
        let text = motion.joined(separator: "\n")
        #expect(Self.count(of: "0.4", in: text) >= 1)
        #expect(Self.count(of: "0.08", in: text) >= 1)
        #expect(Self.count(of: "동작 줄이기", in: text) >= 1)
        #expect(Self.count(of: "matchedGeometryEffect", in: text) >= 1)

        // 대조군: 움직임 절은 컴포넌트 절 앞에 있다.
        let motionIndex = try #require(motionIndices.first)
        let componentsIndex = try #require(
            lines.firstIndex { $0.trimmingCharacters(in: .whitespaces) == "## 컴포넌트" },
            "컴포넌트 절을 찾지 못했다"
        )
        #expect(componentsIndex > motionIndex)
    }

    @Test("IOS-32 V15 open-questions.md ## 기획 절에 다시 잇기와 자동 묶음이 함께 든 줄 1개")
    func openQuestionsKeepsBundleRule() throws {
        let openQuestions = try Self.document("docs/open-questions.md")
        let planning = Self.section(titled: "## 기획", in: openQuestions)
        try #require(!planning.isEmpty, "기획 절을 찾지 못했다")
        let bundleRuleLines = planning.filter { $0.contains("다시 잇기") && $0.contains("자동 묶음") }
        #expect(bundleRuleLines.count == 1)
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
        lines(from: heading, untilPrefix: "## ", in: text)
    }

    /// `heading` 줄부터 다음 `### `로 시작하는 줄 전까지(제목 줄 포함). `#### `는 끊지 않는다.
    private static func subsection(titled heading: String, in text: String) -> [String] {
        lines(from: heading, untilPrefix: "### ", in: text)
    }

    private static func lines(from heading: String, untilPrefix prefix: String, in text: String) -> [String] {
        let lines = text.components(separatedBy: .newlines)
        guard let start = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == heading }) else {
            return []
        }
        var result = [lines[start]]
        for line in lines[(start + 1)...] {
            if line.hasPrefix(prefix) { break }
            result.append(line)
        }
        return result
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
