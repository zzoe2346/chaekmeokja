import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct MySentenceCardTests {
    private typealias Fixtures = MySentencesFixtures

    @Test("IOS-21 V10 출처는 책 제목과 쪽, 쪽 없음은 제목만, 책 없음은 출처 없음")
    func footerTextJoinsSourceAndSavedDay() async throws {
        let savedAt = Fixtures.date("2026-11-05T12:00:00+09:00")
        let items = [
            Highlight(id: "hl_3", text: "작은 습관이 큰 차이를 만든다", page: 132, savedAt: savedAt, book: Fixtures.bookA),
            Highlight(id: "hl_2", text: "쪽수가 없는 문장", page: nil, savedAt: savedAt, book: Fixtures.bookA),
            Highlight(id: "hl_1", text: "책이 없는 문장", page: 7, savedAt: savedAt, book: nil),
        ]
        let harness = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(.success(Fixtures.page(items)))
        )

        await harness.model.onAppear()

        let rows = harness.model.rows
        try #require(rows.count == 3)
        #expect(rows.map(\.id) == ["hl_3", "hl_2", "hl_1"])

        #expect(rows[0].source == "아주 작은 습관의 힘, 132쪽")

        // page null → 제목만
        #expect(rows[1].source == "아주 작은 습관의 힘")

        // book null → 날짜만
        #expect(rows[2].source == nil)
    }

    @Test("IOS-21 V11 카드가 쓰는 text와 출처가 첫 쪽 뒤 다음 쪽까지 이어진다")
    func cardValuesContinueAcrossPages() async throws {
        let firstPage = Fixtures.highlights(from: 1, count: 20)
        let secondPage = Fixtures.highlights(from: 21, count: 5)
        let harness = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(
                .success(Fixtures.page(firstPage, nextCursor: "c1")),
                .success(Fixtures.page(secondPage, nextCursor: nil))
            )
        )

        await harness.model.onAppear()

        try #require(harness.model.rows.count == 20)
        #expect(harness.model.rows.map(\.text) == firstPage.map(\.text))
        #expect(harness.model.rows[0].source == "아주 작은 습관의 힘, 1쪽")
        #expect(harness.model.rows[19].source == "아주 작은 습관의 힘, 20쪽")

        let lastID = try #require(harness.model.rows.last?.id)
        await harness.model.rowDidAppear(id: lastID)

        #expect(harness.highlightsAPI.calls.map(\.cursor) == [nil, "c1"])
        let rows = harness.model.rows
        try #require(rows.count == 25)
        #expect(rows.map(\.id) == (firstPage + secondPage).map(\.id))
        #expect(rows.map(\.text) == (firstPage + secondPage).map(\.text))
        #expect(rows.map(\.source) == (1...25).map { "아주 작은 습관의 힘, \($0)쪽" })
    }
}
