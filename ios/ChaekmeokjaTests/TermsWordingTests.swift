import Foundation
import Testing

/// 화면 용어를 "오늘의 문장", "해볼 것 / 해본 것"으로 맞춘 것(SEO-168): String Catalog의 ko 값과 CLAUDE.md 용어표.
@Suite
struct TermsWordingTests {
    @Test(
        "SEO-168 V1 카탈로그 키 넷 → library.today.accessibilityHint \"오늘의 문장을 열어요\", actionSuggest.title \"이번 독서 문장으로 해볼 것\", actionList.emptyDetail \"독서를 마치면 남긴 문장으로 해볼 것을 제안해 드려요\", guide.branch.body \"한 문장이 해볼 것이 되고,\\n다시 꺼내 볼 문장이 돼요\""
    )
    func fourKeysHaveNewValues() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["library.today.accessibilityHint"] == ["오늘의 문장을 열어요"])
        #expect(catalog.koValues["actionSuggest.title"] == ["이번 독서 문장으로 해볼 것"])
        #expect(catalog.koValues["actionList.emptyDetail"] == ["독서를 마치면 남긴 문장으로 해볼 것을 제안해 드려요"])
        #expect(catalog.koValues["guide.branch.body"] == ["한 문장이 해볼 것이 되고,\n다시 꺼내 볼 문장이 돼요"])
    }

    @Test(
        "SEO-168 V2 카탈로그 ko 값 → \"해볼 만한\", \"해볼 일\", \"복습 카드\"가 든 값 0개. 대조군: \"해볼 것\"·\"해본 것\"이 든 기존 값 15개는 그대로"
    )
    func oldWordsGoneAndKeptValuesStay() throws {
        let catalog = try CopySupport.loadCatalog()
        let allValues = catalog.koValues.values.flatMap { $0 }
        for word in ["해볼 만한", "해볼 일", "복습 카드"] {
            let found = allValues.filter { $0.contains(word) }
            #expect(found.isEmpty, "\(word): \(found)")
        }

        // 대조군: 같은 읽기로 기존 "해볼 것"·"해본 것" 값 15개를 찾는다.
        let kept: [String: String] = [
            "actionDetail.deleteBody": "해볼 것과 해본 것 목록에서 빠져요",
            "actionDetail.editField": "해볼 것",
            "actionDetail.headerDone": "해본 것",
            "actionDetail.headerTodo": "해볼 것",
            "actionDetail.markTodo": "해볼 것으로 되돌리기",
            "actionList.doneHeader": "해본 것 %lld개",
            "actionList.doneSection": "해본 것",
            "actionList.emptyTitle": "아직 해볼 것이 없어요",
            "actionList.markDone": "해본 것으로 표시",
            "actionList.markedDone": "해본 것으로 표시됨",
            "actionList.todoHeader": "해볼 것 %lld개",
            "actionSuggest.editField": "해볼 것",
            "actionSuggest.pickGuide": "해볼 것을 골라 주세요. 여러 개 골라도 돼요",
            "bookDetail.action.done": "해본 것",
            "bookDetail.action.todo": "해볼 것",
        ]
        #expect(kept.count == 15)
        for (key, value) in kept {
            #expect(catalog.koValues[key] == [value], "\(key)")
        }
    }

    @Test(
        "SEO-168 V3 CLAUDE.md 용어표 → \"복습, 오늘의 복습 문장\" 없음, `reminder` 줄의 화면 이름이 \"오늘의 문장\". 대조군: 해보기 줄은 `action` 그대로"
    )
    func termsTableNamesTodaySentence() throws {
        let table = try Self.termsTable()

        // 대조군: 같은 읽기로 바뀌지 않는 줄을 찾는다.
        let action = try Self.row(containing: "`action`", in: table)
        #expect(Self.screenName(of: action) == "해보기")

        #expect(table.filter { $0.contains("복습, 오늘의 복습 문장") }.isEmpty)
        let reminder = try Self.row(containing: "`reminder`", in: table)
        #expect(Self.screenName(of: reminder) == "오늘의 문장", "\(reminder)")
    }

    @Test(
        "SEO-168 V4 CLAUDE.md 용어표 → \"해볼 것\"과 \"해본 것\"을 담은 상태 줄 하나, 그 줄이 `doneAt`을 말함. 대조군: 되짚어 보기 줄은 `review` 그대로"
    )
    func termsTableHasActionStateRow() throws {
        let table = try Self.termsTable()

        let review = try Self.row(containing: "`review` (S08, REV)", in: table)
        #expect(Self.screenName(of: review) == "되짚어 보기")

        let state = try Self.row(containing: "해본 것", in: table)
        #expect(state.contains("해볼 것"), "\(state)")
        #expect(state.contains("doneAt"), "\(state)")
    }

    // MARK: - 읽기

    private static var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
            .deletingLastPathComponent()  // 저장소 루트
    }

    /// CLAUDE.md `## 용어`부터 다음 `## ` 앞까지의 표 줄(`| `로 시작).
    private static func termsTable() throws -> [String] {
        let text = try String(contentsOf: repoRoot.appendingPathComponent("CLAUDE.md"), encoding: .utf8)
        let lines = text.components(separatedBy: "\n")
        let start = try #require(lines.firstIndex(of: "## 용어"), "## 용어 없음")
        let rest = lines[(start + 1)...]
        let end = rest.firstIndex { $0.hasPrefix("## ") } ?? lines.endIndex
        let rows = lines[(start + 1)..<end].filter { $0.hasPrefix("| ") }
        try #require(rows.count >= 3, "\(rows)")
        return Array(rows)
    }

    /// `needle`을 담은 표 줄 하나.
    private static func row(containing needle: String, in table: [String]) throws -> String {
        let rows = table.filter { $0.contains(needle) }
        try #require(rows.count == 1, "\(needle): \(rows)")
        return rows[0]
    }

    /// 표 줄의 첫 칸(화면 이름), 앞뒤 공백 뺌.
    private static func screenName(of row: String) -> String {
        let cells = row.split(separator: "|", omittingEmptySubsequences: true)
        return cells.first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
    }
}
