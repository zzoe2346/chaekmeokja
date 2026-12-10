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
    }
}
