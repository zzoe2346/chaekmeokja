import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 주 데이터는 받았는데 함께 받는 보조 데이터(책 제목, 부제, 문장 목록)만 실패한 뒤 회복하는지.
@Suite
@MainActor
struct SecondaryDataRetryTests {
    @Test("ACT-05 V28 요약과 책 제목이 함께 실패 → 다시 해 보기 → 요약과 책 제목 둘 다 보임")
    func summaryRetryReloadsBookTitle() async throws {
        let harness = SummaryHarness(
            summary: [.failure(SummaryFixtures.offline), .success(SummaryFixtures.summary())],
            book: [.failure(SummaryFixtures.offline), .success(SummaryFixtures.book())]
        )

        await harness.model.onAppear()
        try #require(harness.model.phase == .failed)

        await harness.model.retry()

        #expect(harness.model.phase == .loaded)
        #expect(harness.model.bookTitle == SummaryFixtures.bookTitle)
    }

    @Test("ACT-01 V39 제안과 부제(요약)가 함께 실패 → 다시 해 보기 → 제안과 부제 \"N분 읽고 문장 M개\" 둘 다 보임")
    func actionSuggestRetryReloadsHeader() async throws {
        let harness = ActionSuggestHarness(
            suggestionAPI: FakeActionSuggestionAPI(suggestions: [
                .failure(ActionSuggestFixtures.offline), .success(ActionSuggestFixtures.proposed()),
            ]),
            summaryAPI: FakeSessionSummaryAPI(
                .failure(ActionSuggestFixtures.offline), .success(ActionSuggestFixtures.summary()))
        )

        await harness.model.onAppear()
        try #require(harness.model.phase == .failed)
        try #require(harness.model.headerText == nil)

        await harness.model.retry()

        #expect(harness.model.phase == .proposed)
        #expect(harness.model.headerText != nil)
        #expect(harness.summaryAPI.calls.count == 2)
    }

    @Test(
        "LIB-04 V31 책은 받고 이 책의 문장만 실패 → 빈 안내 \"찍으면…\" 대신 \"문장을 불러오지 못했어요\"와 다시 해 보기. 누르면 문장 3줄. 대조군: 문장이 정말 0개 → 빈 안내"
    )
    func bookDetailHighlightsFailureIsNotEmpty() async throws {
        let items = BookDetailFixtures.highlights(from: 1, count: 3)
        let harness = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(BookDetailFixtures.book(highlightCount: 3))),
            highlightsAPI: FakeBookHighlightsAPI(
                .failure(APIError.network(.notConnectedToInternet)),
                .success(BookDetailFixtures.highlightPage(items))
            )
        )

        await harness.model.onAppear()

        #expect(harness.model.phase == .loaded)
        #expect(harness.model.emptyHintText == nil)
        #expect(harness.model.showsHighlightsFailure)

        await harness.model.retryHighlights()

        #expect(harness.model.highlightRows.map(\.id) == ["hl_1", "hl_2", "hl_3"])
        #expect(!harness.model.showsHighlightsFailure)
        #expect(harness.bookDetailAPI.calls.count == 1)

        // 대조군: 문장이 정말 0개
        let control = BookDetailHarness(bookDetailAPI: FakeBookDetailAPI(.success(BookDetailFixtures.book())))

        await control.model.onAppear()

        #expect(!control.model.showsHighlightsFailure)
        #expect(control.model.emptyHintText == "읽다가 표시한 페이지를 찍으면 문장과 해보기가 여기에 모여요")
    }

    @Test("SES-03 V80 세션은 받고 책 제목만 실패 → 앱이 앞으로 오면 책 제목을 다시 받음")
    func readingRetriesBookTitle() async throws {
        let bookDetailAPI = FakeBookDetailAPI(
            .failure(APIError.network(.notConnectedToInternet)),
            .success(BookDetailFixtures.book(id: "bk_1", title: ReadingFixtures.bookTitle))
        )
        let model = ReadingModel(
            sessionId: ReadingFixtures.sessionId,
            sessionAPI: FakeSessionReadingAPI(),
            store: DataStore(bookDetailAPI: bookDetailAPI),
            uploadQueue: nil,
            onRoute: { _ in },
            onNotFound: {}
        )

        await model.onAppear()
        try #require(model.bookTitle == nil)
        #expect(model.message == nil)

        await model.sceneBecameActive()

        #expect(model.bookTitle == ReadingFixtures.bookTitle)
    }
}
