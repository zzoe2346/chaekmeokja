import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct MySentencesListTests {
    private typealias Fixtures = MySentencesFixtures

    @Test(
        "MY-01 V1 첫 쪽 3개 → 줄 3개 최근 순, 줄마다 문장·\"[책 제목], 132쪽\"·상대 날짜 / page null → \"[책 제목]\" / book null → 출처 줄 없음"
    )
    func showsRowsWithSourceAndRelativeDay() async throws {
        let items = [
            Highlight(
                id: "hl_3",
                text: "작은 습관이 큰 차이를 만든다",
                page: 132,
                savedAt: Fixtures.date("2026-11-08T09:00:00+09:00"),
                book: Fixtures.bookA
            ),
            Highlight(
                id: "hl_2",
                text: "새는 알에서 나오려고 투쟁한다",
                page: nil,
                savedAt: Fixtures.date("2026-11-07T12:00:00+09:00"),
                book: Fixtures.bookB
            ),
            Highlight(
                id: "hl_1",
                text: "책이 없는 문장",
                page: 7,
                savedAt: Fixtures.date("2026-11-05T12:00:00+09:00"),
                book: nil
            ),
        ]
        let harness = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(.success(Fixtures.page(items)))
        )

        await harness.model.onAppear()

        #expect(harness.highlightsAPI.calls == [HighlightListCall(bookId: nil, query: nil, cursor: nil)])
        #expect(harness.model.phase == .loaded)
        let rows = harness.model.rows
        try #require(rows.count == 3)
        #expect(rows.map(\.id) == ["hl_3", "hl_2", "hl_1"])
        #expect(rows.map(\.text) == ["작은 습관이 큰 차이를 만든다", "새는 알에서 나오려고 투쟁한다", "책이 없는 문장"])

        #expect(rows[0].source == "아주 작은 습관의 힘, 132쪽")
        #expect(rows[0].savedText == "오늘")

        // page null → 제목만
        #expect(rows[1].source == "데미안")
        #expect(rows[1].savedText == "어제")

        // book null → 출처 줄 없음
        #expect(rows[2].source == nil)
        #expect(rows[2].savedText == "3일 전")

        #expect(harness.model.emptyState == nil)
        #expect(harness.model.failure == nil)
        #expect(harness.model.loadMoreMessage == nil)
    }

    @Test(
        "MY-01 V2 첫 쪽 20개, nextCursor \"c1\" → 마지막 줄이 보임 → cursor=c1 1번. 같은 때 마지막 줄 보임을 두 번 더 → 요청 합 1번. 대조군: nextCursor null → 더 부르지 않음"
    )
    func loadsNextPageOnceAtTheEnd() async throws {
        let firstPage = Fixtures.highlights(from: 1, count: 20)
        let secondPage = Fixtures.highlights(from: 21, count: 5)
        let harness = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(
                holdCursor: "c1",
                .success(Fixtures.page(firstPage, nextCursor: "c1")),
                .success(Fixtures.page(secondPage, nextCursor: nil))
            )
        )

        await harness.model.onAppear()
        try #require(harness.model.rows.count == 20)
        let lastID = try #require(harness.model.rows.last?.id)
        #expect(lastID == "hl_20")

        let first = Task { await harness.model.rowDidAppear(id: lastID) }
        await harness.waitForHighlightCalls(2)
        try #require(harness.highlightsAPI.callCount == 2)

        // 다음 쪽이 오기 전에 마지막 줄이 두 번 더 보임
        await harness.model.rowDidAppear(id: lastID)
        await harness.model.rowDidAppear(id: lastID)

        #expect(harness.highlightsAPI.callCount == 2)

        harness.highlightsAPI.release()
        await first.value

        #expect(
            harness.highlightsAPI.calls == [
                HighlightListCall(bookId: nil, query: nil, cursor: nil),
                HighlightListCall(bookId: nil, query: nil, cursor: "c1"),
            ])
        #expect(harness.model.rows.map(\.id) == (firstPage + secondPage).map(\.id))

        // 대조군: nextCursor null
        let control = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(.success(Fixtures.page(firstPage, nextCursor: nil)))
        )

        await control.model.onAppear()
        let controlLastID = try #require(control.model.rows.last?.id)
        await control.model.rowDidAppear(id: controlLastID)

        #expect(control.highlightsAPI.callCount == 1)
        #expect(control.model.rows.count == 20)
    }

    @Test(
        "MY-01 V3 둘째 쪽 연결 실패 → 앞 20줄 그대로, \"더 불러오지 못했어요\". 다시 해 보기에 200 → 줄 이어 붙음, 문구 없음"
    )
    func keepsRowsWhenNextPageFails() async throws {
        let firstPage = Fixtures.highlights(from: 1, count: 20)
        let secondPage = Fixtures.highlights(from: 21, count: 5)
        let harness = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(
                .success(Fixtures.page(firstPage, nextCursor: "c1")),
                .failure(Fixtures.offline),
                .success(Fixtures.page(secondPage, nextCursor: nil))
            )
        )

        await harness.model.onAppear()
        let lastID = try #require(harness.model.rows.last?.id)
        await harness.model.rowDidAppear(id: lastID)

        #expect(harness.highlightsAPI.callCount == 2)
        #expect(harness.model.rows.map(\.id) == firstPage.map(\.id))
        #expect(harness.model.phase == .loaded)
        #expect(harness.model.failure == nil)
        #expect(harness.model.loadMoreMessage == "더 불러오지 못했어요")

        // 다시 해 보기에 200
        await harness.model.retryMore()

        #expect(harness.highlightsAPI.calls.map(\.cursor) == [nil, "c1", "c1"])
        #expect(harness.model.rows.map(\.id) == (firstPage + secondPage).map(\.id))
        #expect(harness.model.loadMoreMessage == nil)
    }

    @Test(
        "MY-01 V8 모든 책, 검색어 없음, 빈 첫 쪽 → \"아직 남긴 문장이 없어요\" / 한 책 빈 첫 쪽 → \"이 책에 남긴 문장이 없어요\""
    )
    func showsEmptyStateForAllBooksAndOneBook() async throws {
        let all = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(.success(Fixtures.page([])))
        )

        await all.model.onAppear()

        #expect(all.highlightsAPI.calls == [HighlightListCall(bookId: nil, query: nil, cursor: nil)])
        #expect(all.model.phase == .loaded)
        #expect(all.model.rows.isEmpty)
        let allEmpty = try #require(all.model.emptyState)
        #expect(allEmpty.title == "아직 남긴 문장이 없어요")
        #expect(allEmpty.detail == "독서를 하며 표시한 쪽을 찍으면 여기에 모여요")
        #expect(all.model.failure == nil)

        // 한 책으로 연 목록
        let oneBook = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(.success(Fixtures.page([]))),
            bookId: "bk_A"
        )

        await oneBook.model.onAppear()

        #expect(oneBook.highlightsAPI.calls == [HighlightListCall(bookId: "bk_A", query: nil, cursor: nil)])
        #expect(oneBook.model.phase == .loaded)
        #expect(oneBook.model.rows.isEmpty)
        let oneEmpty = try #require(oneBook.model.emptyState)
        #expect(oneEmpty.title == "이 책에 남긴 문장이 없어요")
        #expect(oneBook.model.failure == nil)
    }

    @Test(
        "MY-01 V9 첫 쪽 연결 실패 / 500 → \"문장을 불러오지 못했어요\", 다시 해 보기에 200 → 목록. 대조군: 책 목록만 실패 → 목록은 보이고 머리 \"최근에 남긴 순\"(개수 없음)"
    )
    func showsLoadErrorAndRetries() async throws {
        let items = Fixtures.highlights(from: 1, count: 3)

        for error in [Fixtures.offline, Fixtures.serverError] {
            let harness = MySentencesHarness(
                highlightsAPI: FakeHighlightListAPI(
                    .failure(error),
                    .success(Fixtures.page(items))
                )
            )

            await harness.model.onAppear()

            #expect(harness.model.phase == .failed)
            #expect(harness.model.rows.isEmpty)
            #expect(
                harness.model.failure
                    == MySentencesModel.Message(title: "문장을 불러오지 못했어요", detail: "잠시 뒤에 다시 해 주세요"))
            #expect(harness.model.emptyState == nil)

            // 다시 해 보기에 200
            await harness.model.retry()

            #expect(harness.highlightsAPI.calls.map(\.cursor) == [nil, nil])
            #expect(harness.model.phase == .loaded)
            #expect(harness.model.rows.map(\.id) == items.map(\.id))
            #expect(harness.model.failure == nil)
        }

        // 대조군: 책 목록만 실패
        let control = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(.success(Fixtures.page(items))),
            booksAPI: FakeAllBooksAPI(.failure(Fixtures.offline))
        )

        await control.model.onAppear()

        #expect(!control.booksAPI.cursors.isEmpty)
        #expect(control.model.phase == .loaded)
        #expect(control.model.rows.map(\.id) == items.map(\.id))
        #expect(control.model.failure == nil)
        #expect(control.model.header == "최근에 남긴 순")
    }

    @Test(
        "MY-01 V71 책 목록만 실패 → 머리 \"최근에 남긴 순\". 당겨서 새로 고침에 200 → GET /books 다시, 머리 \"최근에 남긴 순, 21개\", 시트 \"모든 책 21개\". 다시 해 보기도 책 목록을 다시 받음"
    )
    func refreshRecoversBooksAfterFailure() async throws {
        let items = Fixtures.highlights(from: 1, count: 3)
        let harness = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(.success(Fixtures.page(items))),
            booksAPI: FakeAllBooksAPI(.failure(Fixtures.offline), .success(Fixtures.books))
        )

        await harness.model.onAppear()
        try #require(harness.model.header == "최근에 남긴 순")
        #expect(harness.model.bookOptions.isEmpty)

        await harness.model.refresh()

        #expect(harness.booksAPI.cursors == [nil, nil])
        #expect(harness.model.header == "최근에 남긴 순, 21개")
        #expect(harness.model.allBooksOption.countText == "21개")
        #expect(harness.model.bookOptions.count == 2)

        // 다시 해 보기: 첫 쪽과 책 목록 둘 다 실패했다가 회복
        let retried = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(.failure(Fixtures.offline), .success(Fixtures.page(items))),
            booksAPI: FakeAllBooksAPI(.failure(Fixtures.offline), .success(Fixtures.books))
        )
        await retried.model.onAppear()
        try #require(retried.model.phase == .failed)

        await retried.model.retry()

        #expect(retried.booksAPI.cursors == [nil, nil])
        #expect(retried.model.phase == .loaded)
        #expect(retried.model.header == "최근에 남긴 순, 21개")
    }
}
