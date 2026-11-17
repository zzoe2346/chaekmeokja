import Foundation
import Testing

/// 문서가 되짚어 보기 묶기를 한 규칙(누른 문장만 골라지고 "묶기"로 잇는다)으로 적는지 본다
/// (`2026-11-17-ios-review-grouping` IOS-32).
@Suite
struct ReviewGroupingDocTests {
    @Test(
        "IOS-32 V9 design-system.md의 ### SelectRow부터 다음 ### 까지에 묶기 1번 이상, 다시 잇기 0번, scissors 1번 이상, 자동으로 묶음 0번. 대조군: 나누기 1번 이상"
    )
    func selectRowDescribesOneGroupingRule() throws {
        let designSystem = try Self.document("docs/design/design-system.md")
        let selectRow = Self.subsection(titled: "### SelectRow", in: designSystem)
        try #require(!selectRow.isEmpty, "SelectRow 절을 찾지 못했다")
        let text = selectRow.joined(separator: "\n")

        #expect(Self.count(of: "묶기", in: text) >= 1)
        #expect(Self.count(of: "다시 잇기", in: text) == 0)
        #expect(Self.count(of: "scissors", in: text) >= 1)
        #expect(Self.count(of: "자동으로 묶음", in: text) == 0)
        // 대조군: 나누기는 그대로 적혀 있다.
        #expect(Self.count(of: "나누기", in: text) >= 1)
    }

    @Test("IOS-32 V10 open-questions.md에 B1 0번, 자동 묶음 0번. 대조군: ## 기획 절이 1개")
    func openQuestionsDropsGroupingQuestion() throws {
        let openQuestions = try Self.document("docs/open-questions.md")

        #expect(Self.count(of: "B1", in: openQuestions) == 0)
        #expect(Self.count(of: "자동 묶음", in: openQuestions) == 0)
        // 대조군: 기획 절은 남아 있다.
        let planningHeadings = openQuestions.components(separatedBy: .newlines).filter {
            $0.trimmingCharacters(in: .whitespaces) == "## 기획"
        }
        #expect(planningHeadings.count == 1)
    }

    @Test(
        "IOS-32 V11 events.md에 group\\_joined 1번, group\\_rejoined 0번, 다시 합치기 0번. 대조군: group\\_split 1번"
    )
    func eventsNameJoinAsGroupJoined() throws {
        let events = try Self.document("docs/common/events.md")

        #expect(Self.count(of: #"group\_joined"#, in: events) == 1)
        #expect(Self.count(of: #"group\_rejoined"#, in: events) == 0)
        #expect(Self.count(of: "다시 합치기", in: events) == 0)
        // 대조군: 나누기 이벤트 이름은 그대로다.
        #expect(Self.count(of: #"group\_split"#, in: events) == 1)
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
