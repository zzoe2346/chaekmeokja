import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct BookDetailTests {
    private typealias Fixtures = BookDetailFixtures

    @Test(
        "LIB-04 V20 책 상세 열기 → GET /books/{id} 1번, GET /highlights?bookId=…&limit=3 1번"
    )
    func opensWithTwoRequests() async throws {
        let harness = BookDetailHarness(
            id: "bk_1",
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(id: "bk_1")))
        )

        await harness.model.onAppear()

        #expect(harness.bookDetailAPI.calls == ["bk_1"])
        #expect(
            harness.highlightsAPI.calls == [BookHighlightListCall(bookId: "bk_1", query: nil, cursor: nil, limit: 3)])
        #expect(harness.model.phase == .loaded)
    }

    @Test("LIB-04 V21 머리: status reading → 칩 \"읽는 중\" / finished → \"다 읽음\" / author null → 저자 줄 없음")
    func headerShowsStatusChipAndAuthor() async throws {
        let reading = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(
                .success(Fixtures.book(title: "아주 작은 습관의 힘", author: "제임스 클리어", status: .reading)))
        )
        await reading.model.onAppear()

        #expect(reading.model.title == "아주 작은 습관의 힘")
        #expect(reading.model.statusChipText == "읽는 중")
        #expect(reading.model.authorText == "제임스 클리어")

        let finished = BookDetailHarness(
            id: "bk_2",
            bookDetailAPI: FakeBookDetailAPI(
                .success(Fixtures.book(id: "bk_2", title: "데미안", author: nil, status: .finished)))
        )
        await finished.model.onAppear()

        #expect(finished.model.title == "데미안")
        #expect(finished.model.statusChipText == "다 읽음")
        #expect(finished.model.authorText == nil)
    }

    @Test(
        "LIB-04 V22 세션 readSeconds 2520 → \"42분\" / 119 → \"1분\" / 30 → \"1분 미만\" / startedAt 2026-11-07 → \"11월 7일\", 2025-12-30 → \"2025년 12월 30일\" / sessions 20개, sessionTotal 25 → 3줄, 더 보기를 누르면 20줄과 \"최근 20번만 보여요\"(QA10-10). 대조군: sessionTotal 20 → 그 줄 없음 / sessions [] → 독서 기록 칸 없음"
    )
    func sessionRows() async throws {
        let sessions = [
            Fixtures.session(
                "ses_1", startedAt: Fixtures.date("2026-11-07T03:00:00Z"), readSeconds: 2520, highlightCount: 4),
            Fixtures.session(
                "ses_2", startedAt: Fixtures.date("2025-12-30T03:00:00Z"), readSeconds: 119, highlightCount: 0),
            Fixtures.session(
                "ses_3", startedAt: Fixtures.date("2026-11-01T03:00:00Z"), readSeconds: 30, highlightCount: 1),
        ]
        let harness = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(sessions: sessions, sessionTotal: 3)))
        )
        await harness.model.onAppear()

        #expect(harness.model.showsSessions)
        let rows = harness.model.sessionRows
        try #require(rows.count == 3)
        #expect(rows[0].readTimeText == "42분")
        #expect(rows[0].dateText == "11월 7일")
        #expect(rows[0].highlightCountText == "문장 4개")
        #expect(rows[1].readTimeText == "1분")
        #expect(rows[1].dateText == "2025년 12월 30일")
        #expect(rows[1].highlightCountText == "문장 0개")
        #expect(rows[2].readTimeText == "1분 미만")
        #expect(rows[2].highlightCountText == "문장 1개")
        #expect(harness.model.sessionsLimitText == nil)

        // 20개를 받았고 모두 25번
        let limited = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(
                .success(Fixtures.book(sessions: Fixtures.sessions(from: 1, count: 20), sessionTotal: 25)))
        )
        await limited.model.onAppear()

        #expect(limited.model.sessionRows.count == 3)
        #expect(limited.model.sessionsLimitText == nil)
        limited.model.showAllSessions()
        #expect(limited.model.sessionRows.count == 20)
        #expect(limited.model.sessionsLimitText == "최근 20번만 보여요")

        // 대조군: 받은 수와 모두가 같음
        let complete = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(
                .success(Fixtures.book(sessions: Fixtures.sessions(from: 1, count: 20), sessionTotal: 20)))
        )
        await complete.model.onAppear()
        complete.model.showAllSessions()

        #expect(complete.model.sessionRows.count == 20)
        #expect(complete.model.sessionsLimitText == nil)

        // 대조군: 세션 없음
        let empty = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(sessions: [], sessionTotal: 0)))
        )
        await empty.model.onAppear()

        #expect(empty.model.phase == .loaded)
        #expect(!empty.model.showsSessions)
        #expect(empty.model.sessionRows.isEmpty)
        #expect(empty.model.sessionsLimitText == nil)
    }

    @Test("LIB-04 V22b 세션 startedAt 2026-11-06T16:00:00Z, 시간대 Asia/Seoul → \"11월 7일\" / 시간대 UTC → \"11월 6일\"")
    func sessionDateFollowsTimeZone() async throws {
        func book() -> FakeBookDetailAPI {
            FakeBookDetailAPI(
                .success(
                    Fixtures.book(sessions: [
                        Fixtures.session("ses_1", startedAt: Fixtures.date("2026-11-06T16:00:00Z"))
                    ])))
        }

        let seoul = BookDetailHarness(bookDetailAPI: book(), timeZone: Fixtures.seoul)
        await seoul.model.onAppear()
        #expect(seoul.model.sessionRows.map(\.dateText) == ["11월 7일"])

        let utc = BookDetailHarness(bookDetailAPI: book(), timeZone: Fixtures.utc)
        await utc.model.onAppear()
        #expect(utc.model.sessionRows.map(\.dateText) == ["11월 6일"])
    }

    @Test(
        "LIB-04 V23 문장 3줄, highlightCount 12 → \"문장 12개 모두 보기\", 누르면 ④ 문장 목록이 bookId로 거름 / highlightCount 3 → 모두 보기 없음 / 0 → 칸 없음. 문장 줄을 누름 → .highlight(id)"
    )
    func highlightRowsAndShowAll() async throws {
        let harness = BookDetailHarness(
            id: "bk_1",
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(id: "bk_1", highlightCount: 12))),
            highlightsAPI: FakeBookHighlightsAPI(
                .success(Fixtures.highlightPage(Fixtures.highlights(from: 1, count: 3))))
        )
        await harness.model.onAppear()

        #expect(harness.model.showsHighlights)
        let rows = harness.model.highlightRows
        #expect(rows.map(\.id) == ["hl_1", "hl_2", "hl_3"])
        #expect(rows.map(\.text) == ["문장 1", "문장 2", "문장 3"])
        #expect(rows.map(\.pageText) == ["1쪽", "2쪽", "3쪽"])
        #expect(harness.model.allHighlightsText == "문장 12개 모두 보기")

        // 문장 줄을 누름 → S13
        harness.model.selectHighlight(id: "hl_2")
        #expect(harness.recorder.routes.last == AppRoute.highlight("hl_2"))

        // 모두 보기가 여는 ④ 문장 목록: 이 책으로 거른 채 부른다
        let sentences = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(
                .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3)))),
            bookId: "bk_1"
        )
        await sentences.model.onAppear()
        await sentences.waitForHighlightCalls(1)
        #expect(sentences.highlightsAPI.calls.first?.bookId == "bk_1")

        // 대조군: 보인 수와 같음 → 모두 보기 없음
        let exact = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(highlightCount: 3))),
            highlightsAPI: FakeBookHighlightsAPI(
                .success(Fixtures.highlightPage(Fixtures.highlights(from: 1, count: 3))))
        )
        await exact.model.onAppear()

        #expect(exact.model.showsHighlights)
        #expect(exact.model.highlightRows.count == 3)
        #expect(exact.model.allHighlightsText == nil)

        // 대조군: 0개 → 칸 없음
        let none = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(highlightCount: 0))),
            highlightsAPI: FakeBookHighlightsAPI(.success(Fixtures.highlightPage([])))
        )
        await none.model.onAppear()

        #expect(none.model.phase == .loaded)
        #expect(!none.model.showsHighlights)
        #expect(none.model.allHighlightsText == nil)
    }

    @Test("QA1-10 문장 0개 → 빈 안내 한 줄. 대조군: 문장이 있으면 안내 없음")
    func emptyHintWhenNoHighlights() async throws {
        let empty = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(highlightCount: 0))),
            highlightsAPI: FakeBookHighlightsAPI(.success(Fixtures.highlightPage([])))
        )
        await empty.model.onAppear()

        #expect(empty.model.phase == .loaded)
        #expect(empty.model.emptyHintText == "읽다가 마음에 든 쪽을 찍으면 문장이 여기에 모여요")

        // 대조군: 문장이 있으면 칸이 보이므로 안내는 없다
        let withHighlights = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(highlightCount: 1))),
            highlightsAPI: FakeBookHighlightsAPI(
                .success(Fixtures.highlightPage(Fixtures.highlights(from: 1, count: 1))))
        )
        await withHighlights.model.onAppear()

        #expect(withHighlights.model.showsHighlights)
        #expect(withHighlights.model.emptyHintText == nil)
    }

    @Test("LIB-04 V25 GET /books/{id} 404 → \"지운 책이에요\" / 연결 실패 → \"책을 불러오지 못했어요\"")
    func notFoundAndLoadFailure() async throws {
        let missing = BookDetailHarness(
            id: "bk_9",
            bookDetailAPI: FakeBookDetailAPI(.failure(Fixtures.notFound))
        )
        await missing.model.onAppear()

        #expect(missing.bookDetailAPI.calls == ["bk_9"])
        #expect(missing.model.phase == .notFound)
        #expect(missing.model.notFoundMessage == "지운 책이에요")
        #expect(missing.model.failureMessage == nil)

        let offline = BookDetailHarness(
            id: "bk_1",
            bookDetailAPI: FakeBookDetailAPI(.failure(Fixtures.offline))
        )
        await offline.model.onAppear()

        #expect(offline.model.phase == .failed)
        #expect(offline.model.failureMessage == "책을 불러오지 못했어요")
        #expect(offline.model.notFoundMessage == nil)

        // 대조군: 200 → 찾음, 둘 다 없음
        let found = BookDetailHarness(bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book())))
        await found.model.onAppear()

        #expect(found.model.phase == .loaded)
        #expect(found.model.notFoundMessage == nil)
        #expect(found.model.failureMessage == nil)
    }

}
