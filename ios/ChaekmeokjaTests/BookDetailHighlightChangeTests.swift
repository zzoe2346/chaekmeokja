import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 책 상세에서 문장 상세로 가서 문장을 고치거나 지우고 돌아오면 "이 책의 문장"과 개수가 맞는지.
@Suite
@MainActor
struct BookDetailHighlightChangeTests {
    @Test(
        "LIB-04 V32 문장 5개 책, 미리 보기 3줄 → 문장 상세에서 hl_2를 지움 → GET /books/{id}·GET /highlights 다시, 미리 보기에 hl_2 없음, \"문장 4개 모두 보기\""
    )
    func reloadsAfterHighlightDeleted() async throws {
        let before = BookDetailFixtures.highlights(from: 1, count: 3)
        let after = BookDetailFixtures.highlights(from: 1, count: 4).filter { $0.id != "hl_2" }
        let harness = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(
                .success(BookDetailFixtures.book(highlightCount: 5)),
                .success(BookDetailFixtures.book(highlightCount: 4))
            ),
            highlightsAPI: FakeBookHighlightsAPI(
                .success(BookDetailFixtures.highlightPage(before)),
                .success(BookDetailFixtures.highlightPage(after))
            )
        )

        await harness.model.onAppear()
        try #require(harness.model.allHighlightsText == "문장 5개 모두 보기")

        await harness.model.highlightDidChange()

        #expect(harness.bookDetailAPI.calls.count == 2)
        #expect(harness.model.highlightRows.map(\.id) == ["hl_1", "hl_3", "hl_4"])
        #expect(harness.model.allHighlightsText == "문장 4개 모두 보기")
    }

}
