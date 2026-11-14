import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct BookDetailTests {
    private typealias Fixtures = BookDetailFixtures
    private typealias Actions = ActionListFixtures

    @Test(
        "LIB-04 V20 책 상세 열기 → GET /books/{id} 1번, GET /highlights?bookId=…&limit=3 1번, GET /actions?bookId=…&status=todo&limit=3 1번, status=done&limit=3 1번"
    )
    func opensWithFourRequests() async throws {
        let harness = BookDetailHarness(
            id: "bk_1",
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(id: "bk_1")))
        )

        await harness.model.onAppear()

        #expect(harness.bookDetailAPI.calls == ["bk_1"])
        #expect(
            harness.highlightsAPI.calls == [BookHighlightListCall(bookId: "bk_1", query: nil, cursor: nil, limit: 3)])
        #expect(
            harness.actionsAPI.listCalls(.todo) == [
                ActionListCall(status: .todo, bookId: "bk_1", cursor: nil, limit: 3)
            ]
        )
        #expect(
            harness.actionsAPI.listCalls(.done) == [
                ActionListCall(status: .done, bookId: "bk_1", cursor: nil, limit: 3)
            ]
        )
        #expect(harness.actionsAPI.listCalls.count == 2)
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

    @Test(
        "LIB-04 V24 해볼 것 2개, 해본 것 3개, actionCount 5 → 줄 3개(해볼 것 2, 해본 것 1 순), \"해보기 5개 모두 보기\", 누르면 목록이 bookId로 부름. 줄을 누름 → .action(id) / actionCount 0 → 칸 없음"
    )
    func actionRowsAndShowAll() async throws {
        let actionsAPI = FakeActionsAPI(
            todo: [
                .success(
                    Fixtures.actionPage(
                        [
                            Actions.todo("act_1", content: "오늘 2분만 읽기"),
                            Actions.todo("act_2", content: "책상 위를 비우기"),
                        ], todo: 2, done: 3))
            ],
            done: [
                .success(
                    Fixtures.actionPage(
                        [
                            Actions.done("done_1", content: "산책하며 생각하기"),
                            Actions.done("done_2", content: "물 한 잔 마시기"),
                            Actions.done("done_3", content: "일기 쓰기"),
                        ], todo: 2, done: 3))
            ]
        )
        let harness = BookDetailHarness(
            id: "bk_1",
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(id: "bk_1", actionCount: 5))),
            actionsAPI: actionsAPI
        )
        await harness.model.onAppear()

        #expect(harness.model.showsActions)
        let rows = harness.model.actionRows
        #expect(rows.map(\.id) == ["act_1", "act_2", "done_1"])
        #expect(rows.map(\.content) == ["오늘 2분만 읽기", "책상 위를 비우기", "산책하며 생각하기"])
        #expect(rows.map(\.statusText) == ["해볼 것", "해볼 것", "해본 것"])
        #expect(harness.model.allActionsText == "해보기 5개 모두 보기")

        // 줄을 누름 → S18
        harness.model.selectAction(id: "done_1")
        #expect(harness.recorder.routes.last == AppRoute.action("done_1"))

        // 모두 보기가 여는 해보기 목록: 이 책으로 거른 채 부른다
        let listAPI = FakeActionsAPI(todo: [.success(Actions.page(Actions.todos(from: 1, count: 2), todo: 2, done: 3))])
        let list = ActionListHarness(actionsAPI: listAPI, bookId: "bk_1")
        await list.model.appear()
        let firstCall = try #require(listAPI.listCalls(.todo).first)
        #expect(firstCall.bookId == "bk_1")

        // 대조군: 해보기 0개 → 칸 없음
        let none = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(actionCount: 0)))
        )
        await none.model.onAppear()

        #expect(none.model.phase == .loaded)
        #expect(!none.model.showsActions)
        #expect(none.model.actionRows.isEmpty)
        #expect(none.model.allActionsText == nil)
    }

    @Test("QA1-10 문장 0개, 해보기 0개 → 빈 안내 한 줄. 대조군: 문장이 있으면 안내 없음")
    func emptyHintWhenNoHighlightsAndActions() async throws {
        let empty = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(highlightCount: 0, actionCount: 0))),
            highlightsAPI: FakeBookHighlightsAPI(.success(Fixtures.highlightPage([])))
        )
        await empty.model.onAppear()

        #expect(empty.model.phase == .loaded)
        #expect(empty.model.emptyHintText == "읽다가 표시한 페이지를 찍으면 문장과 해보기가 여기에 모여요")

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

    @Test("LIB-04 V25 GET /books/{id} 404 → \"이 책을 찾을 수 없어요\" / 연결 실패 → \"책을 불러오지 못했어요\"")
    func notFoundAndLoadFailure() async throws {
        let missing = BookDetailHarness(
            id: "bk_9",
            bookDetailAPI: FakeBookDetailAPI(.failure(Fixtures.notFound))
        )
        await missing.model.onAppear()

        #expect(missing.bookDetailAPI.calls == ["bk_9"])
        #expect(missing.model.phase == .notFound)
        #expect(missing.model.notFoundMessage == "이 책을 찾지 못했어요")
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

    @Test("LIB-04 V30 S18로 갔다가 돌아옴 → 해보기 두 요청을 1번씩 더")
    func reloadsActionsAfterReturningFromActionDetail() async throws {
        let actionsAPI = FakeActionsAPI(
            todo: [
                .success(Fixtures.actionPage([Actions.todo("act_1", content: "오늘 2분만 읽기")], todo: 1, done: 0)),
                .success(Fixtures.actionPage([], todo: 0, done: 1)),
            ],
            done: [
                .success(Fixtures.actionPage([], todo: 1, done: 0)),
                .success(Fixtures.actionPage([Actions.done("act_1", content: "오늘 2분만 읽기")], todo: 0, done: 1)),
            ]
        )
        let harness = BookDetailHarness(
            id: "bk_1",
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(id: "bk_1", actionCount: 1))),
            actionsAPI: actionsAPI
        )
        await harness.model.onAppear()

        #expect(harness.model.actionRows.map(\.statusText) == ["해볼 것"])

        harness.model.selectAction(id: "act_1")
        #expect(harness.recorder.routes.last == AppRoute.action("act_1"))

        await harness.model.returnedFromAction()

        #expect(
            actionsAPI.listCalls(.todo) == [
                ActionListCall(status: .todo, bookId: "bk_1", cursor: nil, limit: 3),
                ActionListCall(status: .todo, bookId: "bk_1", cursor: nil, limit: 3),
            ])
        #expect(
            actionsAPI.listCalls(.done) == [
                ActionListCall(status: .done, bookId: "bk_1", cursor: nil, limit: 3),
                ActionListCall(status: .done, bookId: "bk_1", cursor: nil, limit: 3),
            ])
        // 책과 문장은 다시 부르지 않는다
        #expect(harness.bookDetailAPI.calls.count == 1)
        #expect(harness.highlightsAPI.calls.count == 1)
        // 새로 받은 해보기를 그린다
        #expect(harness.model.actionRows.map(\.id) == ["act_1"])
        #expect(harness.model.actionRows.map(\.statusText) == ["해본 것"])
    }
}
