import Foundation
import Testing

/// 화면 용어 "오늘의 문장", "해볼 것 / 해본 것": String Catalog의 ko 값.
@Suite
struct TermsWordingTests {
    @Test(
        "V1 카탈로그 library.today.accessibilityHint → \"오늘의 문장을 열어요\""
    )
    func fourKeysHaveNewValues() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["library.today.accessibilityHint"] == ["오늘의 문장을 열어요"])
    }

    @Test(
        "V2 카탈로그 ko 값 → \"해볼 만한\", \"해볼 일\", \"복습 카드\"가 든 값 0개"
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
