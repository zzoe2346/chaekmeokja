import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 책 거르기 시트(문장 탭의 책 칩)의 검색 결과 없음 한 줄(SEO-231 V4)과 책 줄 앞 작은 표지의 색 번호(V3).
@Suite
@MainActor
struct BookFilterSearchEmptyTests {
    private static func allBooksHighlights() -> KeyedHighlightListAPI {
        KeyedHighlightListAPI(
            fallback: .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))))
    }

    @Test(
        "SEO-231 V4 책 거르기 \"책 제목 찾기\"에 \"없는 책\" → bookOptions 0개, bookSearchEmptyText \"찾는 책이 없어요\". 대조군: 빈 칸·공백만 → nil / \"데미\" → 1권, nil"
    )
    func searchWithNoBookShowsOneLine() async throws {
        let harness = MySentencesFilterHarness(highlightsAPI: Self.allBooksHighlights())
        await harness.model.openBookSheet()
        try #require(harness.model.bookOptions.count == 2)

        // 대조군: 검색어 없음
        #expect(harness.model.bookSearchEmptyText == nil)

        harness.model.bookSearchText = "없는 책"

        #expect(harness.model.bookOptions.isEmpty)
        #expect(harness.model.bookSearchEmptyText == "찾는 책이 없어요")

        // 대조군: 공백만
        harness.model.bookSearchText = "   "
        #expect(harness.model.bookOptions.count == 2)
        #expect(harness.model.bookSearchEmptyText == nil)

        // 대조군: 결과 있음
        harness.model.bookSearchText = "데미"
        #expect(harness.model.bookOptions.map(\.title) == ["데미안"])
        #expect(harness.model.bookSearchEmptyText == nil)

        // 대조군: 다시 빈 칸
        harness.model.bookSearchText = ""
        #expect(harness.model.bookSearchEmptyText == nil)
    }

    @Test(
        "SEO-231 V3 책 거르기 책 줄 bk_1·bk_2 → paletteIndex 4·5(서재 표지와 같은 색). 대조군: \"나미야\"로 거르면 남은 bk_2의 5"
    )
    func bookOptionsCarryCoverPaletteIndex() async throws {
        let books = BookPage(
            items: [
                Book(id: "bk_1", title: "데미안", author: nil, highlightCount: 3),
                Book(id: "bk_2", title: "나미야 잡화점", author: nil, highlightCount: 2),
            ],
            nextCursor: nil
        )
        let harness = MySentencesFilterHarness(
            highlightsAPI: Self.allBooksHighlights(),
            booksAPI: FakeAllBooksAPI(.success(books))
        )
        await harness.model.openBookSheet()

        #expect(harness.model.bookOptions.map(\.bookId) == ["bk_1", "bk_2"])
        #expect(harness.model.bookOptions.map(\.paletteIndex) == [4, 5])

        // 대조군: 거른 뒤에도 그 책의 색
        harness.model.bookSearchText = "나미야"
        #expect(harness.model.bookOptions.map(\.paletteIndex) == [5])
    }
}
