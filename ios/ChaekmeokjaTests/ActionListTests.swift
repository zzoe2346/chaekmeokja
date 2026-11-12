import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct ActionListTests {
    private typealias Fixtures = ActionListFixtures

    @Test(
        "MY-06 V1 GET /actions?status=todo 3개, counts {todo: 3, done: 4} → \"해볼 것 3\", 줄 3개, 접힌 \"해본 것 4\". 해본 것 목록 요청 0번 / 펼침 → status=done&limit=20 1번, 줄 4개"
    )
    func showsTodoAndCollapsedDone() async throws {
        let api = FakeActionsAPI(
            todo: [.success(Fixtures.page(Fixtures.todos(from: 1, count: 3), todo: 3, done: 4))],
            done: [.success(Fixtures.page(Fixtures.dones(from: 1, count: 4), todo: 3, done: 4))]
        )
        let harness = ActionListHarness(actionsAPI: api)

        await harness.model.appear()

        #expect(api.listCalls == [ActionListCall(status: .todo, bookId: nil, cursor: nil, limit: 20)])
        #expect(harness.model.phase == .loaded)
        #expect(["해볼 것 3", "해볼 것 3개"].contains(harness.model.todoHeader))
        #expect(harness.model.todoRows.map(\.id) == ["act_1", "act_2", "act_3"])
        #expect(["해본 것 4", "해본 것 4개"].contains(harness.model.doneHeader))
        #expect(harness.model.isDoneExpanded == false)
        #expect(harness.model.doneRows.isEmpty)
        #expect(api.listCalls(.done).isEmpty)
        #expect(harness.model.emptyState == nil)
        #expect(harness.model.failure == nil)

        // 펼침
        await harness.model.expandDone()

        #expect(api.listCalls(.done) == [ActionListCall(status: .done, bookId: nil, cursor: nil, limit: 20)])
        #expect(harness.model.isDoneExpanded == true)
        #expect(harness.model.doneRows.map(\.id) == ["done_1", "done_2", "done_3", "done_4"])
        #expect(harness.model.todoRows.count == 3)
    }

    @Test(
        "MY-06 V2 한 줄: 문구, 첫 출처 “문장”, 책 제목, savedAt 상대 날짜 / 첫 출처 deleted: true → \"지운 문장\" / 해본 것 줄의 날짜는 doneAt"
    )
    func showsRowContentSourceAndDate() async throws {
        let todos = [
            Fixtures.todo(
                "act_1",
                content: "오늘 2분만 읽기",
                savedAt: Fixtures.date("2026-11-07T12:00:00+09:00"),
                sources: [
                    Fixtures.source(text: "작은 습관이 큰 차이를 만든다", bookTitle: "아주 작은 습관의 힘"),
                    Fixtures.source(highlightId: "hl_2", text: "환경이 행동을 만든다", bookTitle: "아주 작은 습관의 힘"),
                ]
            ),
            Fixtures.todo(
                "act_2",
                content: "책상 위를 비우기",
                savedAt: Fixtures.date("2026-11-05T12:00:00+09:00"),
                sources: [
                    Fixtures.source(highlightId: nil, text: nil, page: 7, bookTitle: "데미안", deleted: true),
                    Fixtures.source(highlightId: "hl_3", text: "새는 알에서 나오려고 투쟁한다", bookTitle: "데미안"),
                ]
            ),
        ]
        let dones = [
            Fixtures.done(
                "done_1",
                content: "산책하며 생각하기",
                savedAt: Fixtures.date("2026-10-01T12:00:00+09:00"),
                doneAt: Fixtures.date("2026-11-05T12:00:00+09:00"),
                sources: [Fixtures.source(text: "걷는 동안 생각이 정리된다", bookTitle: "걷기의 인문학")]
            )
        ]
        let api = FakeActionsAPI(
            todo: [.success(Fixtures.page(todos, todo: 2, done: 1))],
            done: [.success(Fixtures.page(dones, todo: 2, done: 1))]
        )
        let harness = ActionListHarness(actionsAPI: api)

        await harness.model.appear()
        let rows = harness.model.todoRows
        try #require(rows.count == 2)

        #expect(rows[0].content == "오늘 2분만 읽기")
        #expect(rows[0].sourceText == "“작은 습관이 큰 차이를 만든다”")
        #expect(rows[0].bookTitle == "아주 작은 습관의 힘")
        #expect(rows[0].dateText == "어제")
        #expect(rows[0].isDone == false)

        // 첫 출처가 지운 문장
        #expect(rows[1].content == "책상 위를 비우기")
        #expect(rows[1].sourceText == "지운 문장")
        #expect(rows[1].bookTitle == "데미안")
        #expect(rows[1].dateText == "3일 전")

        // 해본 것 줄의 날짜는 doneAt(savedAt 10월 1일이 아님)
        await harness.model.expandDone()
        let doneRows = harness.model.doneRows
        try #require(doneRows.count == 1)
        #expect(doneRows[0].content == "산책하며 생각하기")
        #expect(doneRows[0].sourceText == "“걷는 동안 생각이 정리된다”")
        #expect(doneRows[0].bookTitle == "걷기의 인문학")
        #expect(doneRows[0].dateText == "3일 전")
        #expect(doneRows[0].isDone == true)
    }

    @Test(
        "MY-06 V3 첫 쪽 20개, nextCursor \"c1\" → 끝에 닿음 → cursor=c1 1번 더, 줄 합 = 두 쪽 합. 대조군: nextCursor null → 더 부르지 않음"
    )
    func loadsNextPageAtTheEnd() async throws {
        let firstPage = Fixtures.todos(from: 1, count: 20)
        let secondPage = Fixtures.todos(from: 21, count: 5)
        let api = FakeActionsAPI(todo: [
            .success(Fixtures.page(firstPage, nextCursor: "c1", todo: 25, done: 0)),
            .success(Fixtures.page(secondPage, nextCursor: nil, todo: 25, done: 0)),
        ])
        let harness = ActionListHarness(actionsAPI: api)

        await harness.model.appear()
        try #require(harness.model.todoRows.count == 20)
        let lastID = try #require(harness.model.todoRows.last?.id)
        #expect(lastID == "act_20")

        await harness.model.rowDidAppear(id: lastID)

        #expect(
            api.listCalls == [
                ActionListCall(status: .todo, bookId: nil, cursor: nil, limit: 20),
                ActionListCall(status: .todo, bookId: nil, cursor: "c1", limit: 20),
            ])
        #expect(harness.model.todoRows.map(\.id) == (firstPage + secondPage).map(\.id))
        #expect(harness.model.todoRows.count == 25)

        // 대조군: nextCursor null
        let control = ActionListHarness(
            actionsAPI: FakeActionsAPI(todo: [.success(Fixtures.page(firstPage, nextCursor: nil, todo: 20, done: 0))])
        )

        await control.model.appear()
        let controlLastID = try #require(control.model.todoRows.last?.id)
        await control.model.rowDidAppear(id: controlLastID)

        #expect(control.actionsAPI.listCalls.count == 1)
        #expect(control.model.todoRows.count == 20)
    }

    @Test(
        "MY-06 V4 체크 → PATCH {status: \"done\"} 1번, 200 → 그 줄 체크·취소선, 해볼 것 목록에 남음. 다시 불러오기 → 해볼 것에 없고 해본 것에 있음. 대조군: PATCH 500 → 체크 없음, 띠 \"바꾸지 못했어요. 다시 해 주세요\""
    )
    func checkKeepsRowUntilReload() async throws {
        let todos = Fixtures.todos(from: 1, count: 3)
        let dones = Fixtures.dones(from: 1, count: 4)
        let checked = Action(
            id: "act_2", content: "해보기 act_2", status: .done,
            savedAt: todos[1].savedAt, doneAt: Fixtures.now, sources: todos[1].sources)
        let api = FakeActionsAPI(
            todo: [
                .success(Fixtures.page(todos, todo: 3, done: 4)),
                .success(Fixtures.page([todos[0], todos[2]], todo: 2, done: 5)),
            ],
            done: [
                .success(Fixtures.page(dones, todo: 3, done: 4)),
                .success(Fixtures.page([checked] + dones, todo: 2, done: 5)),
            ],
            updates: [.success(checked)]
        )
        let harness = ActionListHarness(actionsAPI: api)

        await harness.model.appear()
        await harness.model.expandDone()
        try #require(harness.model.doneRows.count == 4)

        await harness.model.toggle(id: "act_2")

        #expect(api.updateCalls == [ActionUpdateCall(id: "act_2", content: nil, status: .done)])
        #expect(harness.model.todoRows.map(\.id) == ["act_1", "act_2", "act_3"])
        let row = try #require(harness.model.todoRows.first { $0.id == "act_2" })
        #expect(row.isDone == true)
        #expect(harness.model.todoRows.filter(\.isDone).map(\.id) == ["act_2"])
        #expect(!harness.model.doneRows.map(\.id).contains("act_2"))
        #expect(harness.model.bannerText == nil)

        // 다시 불러오기
        await harness.model.refresh()

        #expect(!harness.model.todoRows.map(\.id).contains("act_2"))
        #expect(harness.model.doneRows.map(\.id).contains("act_2"))
        #expect(harness.model.isDoneExpanded == true)

        // 대조군: PATCH 500
        let control = ActionListHarness(
            actionsAPI: FakeActionsAPI(
                todo: [.success(Fixtures.page(todos, todo: 3, done: 4))],
                updates: [.failure(Fixtures.serverError)]
            )
        )

        await control.model.appear()
        await control.model.toggle(id: "act_2")

        #expect(control.actionsAPI.updateCalls == [ActionUpdateCall(id: "act_2", content: nil, status: .done)])
        let controlRow = try #require(control.model.todoRows.first { $0.id == "act_2" })
        #expect(controlRow.isDone == false)
        #expect(control.model.todoRows.map(\.id) == ["act_1", "act_2", "act_3"])
        #expect(control.model.bannerText == "바꾸지 못했어요. 다시 해 주세요")
    }

    @Test("QA8-05 체크 200 → 머리말 \"해볼 것 2\", \"해본 것 5\" 바로. 다시 풀면 3, 4. 대조군: PATCH 500 → 3, 4 그대로")
    func toggleMovesHeaderCounts() async throws {
        let todos = Fixtures.todos(from: 1, count: 3)
        let api = FakeActionsAPI(todo: [.success(Fixtures.page(todos, todo: 3, done: 4))])
        let harness = ActionListHarness(actionsAPI: api)
        await harness.model.appear()
        try #require(["해볼 것 3", "해볼 것 3개"].contains(harness.model.todoHeader))

        await harness.model.toggle(id: "act_1")
        #expect(["해볼 것 2", "해볼 것 2개"].contains(harness.model.todoHeader))
        #expect(["해본 것 5", "해본 것 5개"].contains(harness.model.doneHeader))
        #expect(harness.model.todoRows.map(\.id) == ["act_1", "act_2", "act_3"])

        await harness.model.toggle(id: "act_1")
        #expect(["해볼 것 3", "해볼 것 3개"].contains(harness.model.todoHeader))
        #expect(["해본 것 4", "해본 것 4개"].contains(harness.model.doneHeader))

        let control = ActionListHarness(
            actionsAPI: FakeActionsAPI(
                todo: [.success(Fixtures.page(todos, todo: 3, done: 4))],
                updates: [.failure(Fixtures.serverError)]
            )
        )
        await control.model.appear()
        await control.model.toggle(id: "act_1")
        #expect(["해볼 것 3", "해볼 것 3개"].contains(control.model.todoHeader))
        #expect(["해본 것 4", "해본 것 4개"].contains(control.model.doneHeader))
    }

    @Test(
        "MY-06 V4b 체크해 둔 줄을 다시 누름 → PATCH {status: \"todo\"} 1번, 200 → 체크·취소선 없음 / 해본 것 줄의 체크를 누름 → {status: \"todo\"} 1번"
    )
    func uncheckSendsTodo() async throws {
        let todos = Fixtures.todos(from: 1, count: 3)
        let dones = Fixtures.dones(from: 1, count: 4)
        let api = FakeActionsAPI(
            todo: [.success(Fixtures.page(todos, todo: 3, done: 4))],
            done: [.success(Fixtures.page(dones, todo: 3, done: 4))]
        )
        let harness = ActionListHarness(actionsAPI: api)

        await harness.model.appear()

        await harness.model.toggle(id: "act_1")
        try #require(harness.model.todoRows.first { $0.id == "act_1" }?.isDone == true)

        // 다시 누름
        await harness.model.toggle(id: "act_1")

        #expect(
            api.updateCalls == [
                ActionUpdateCall(id: "act_1", content: nil, status: .done),
                ActionUpdateCall(id: "act_1", content: nil, status: .todo),
            ])
        let row = try #require(harness.model.todoRows.first { $0.id == "act_1" })
        #expect(row.isDone == false)

        // 해본 것 줄의 체크
        await harness.model.expandDone()
        try #require(harness.model.doneRows.first { $0.id == "done_2" }?.isDone == true)

        await harness.model.toggle(id: "done_2")

        #expect(api.updateCalls.count == 3)
        #expect(api.updateCalls.last == ActionUpdateCall(id: "done_2", content: nil, status: .todo))
        let doneRow = try #require(harness.model.doneRows.first { $0.id == "done_2" })
        #expect(doneRow.isDone == false)
    }

    @Test("MY-06 V5 응답 전 같은 줄을 두 번 체크 → PATCH 1번")
    func doubleCheckSendsOnce() async throws {
        let api = FakeActionsAPI(
            todo: [.success(Fixtures.page(Fixtures.todos(from: 1, count: 3), todo: 3, done: 0))],
            holdUpdates: true
        )
        let harness = ActionListHarness(actionsAPI: api)

        await harness.model.appear()

        let first = Task { await harness.model.toggle(id: "act_1") }
        await harness.waitForUpdateCalls(1)
        try #require(api.updateCalls.count == 1)

        // 응답 전에 같은 줄을 한 번 더
        await harness.model.toggle(id: "act_1")

        #expect(api.updateCalls.count == 1)

        api.releaseUpdates()
        await first.value

        #expect(api.updateCalls == [ActionUpdateCall(id: "act_1", content: nil, status: .done)])
        #expect(harness.model.todoRows.first { $0.id == "act_1" }?.isDone == true)
    }

    @Test("MY-06 V5b A 줄 응답 전에 B 줄을 체크 → B의 PATCH 1번(A와 합쳐 2번). 줄 하나만 막는다")
    func otherRowIsNotBlocked() async throws {
        let api = FakeActionsAPI(
            todo: [.success(Fixtures.page(Fixtures.todos(from: 1, count: 3), todo: 3, done: 0))],
            holdUpdates: true
        )
        let harness = ActionListHarness(actionsAPI: api)

        await harness.model.appear()

        let first = Task { await harness.model.toggle(id: "act_1") }
        await harness.waitForUpdateCalls(1)
        try #require(api.updateCalls.count == 1)

        // A 응답 전에 B
        let second = Task { await harness.model.toggle(id: "act_2") }
        await harness.waitForUpdateCalls(2)

        #expect(api.updateCalls.count == 2)
        #expect(
            api.updateCalls.filter { $0.id == "act_2" } == [ActionUpdateCall(id: "act_2", content: nil, status: .done)])

        api.releaseUpdates()
        await first.value
        await second.value

        #expect(
            Set(api.updateCalls.map(\.id)) == ["act_1", "act_2"])
        #expect(api.updateCalls.count == 2)
    }

    @Test(
        "MY-06 V6 counts {0, 0} → 빈 상태 문구 두 줄 / counts {0, 2} → 빈 상태 아님, \"해볼 것 0\", 해본 것 펼침"
    )
    func showsEmptyStateOnlyWhenBothZero() async throws {
        let empty = ActionListHarness(
            actionsAPI: FakeActionsAPI(
                todo: [.success(Fixtures.page([], todo: 0, done: 0))],
                done: [.success(Fixtures.page([], todo: 0, done: 0))]
            )
        )

        await empty.model.appear()

        #expect(empty.model.phase == .loaded)
        let emptyState = try #require(empty.model.emptyState)
        #expect(emptyState.title == "아직 해볼 것이 없어요")
        #expect(emptyState.detail == "독서를 마치면 남긴 문장으로 해볼 만한 것을 제안해 드려요")
        #expect(empty.model.todoRows.isEmpty)
        #expect(empty.model.failure == nil)

        // counts {0, 2}
        let onlyDone = ActionListHarness(
            actionsAPI: FakeActionsAPI(
                todo: [.success(Fixtures.page([], todo: 0, done: 2))],
                done: [.success(Fixtures.page(Fixtures.dones(from: 1, count: 2), todo: 0, done: 2))]
            )
        )

        await onlyDone.model.appear()

        #expect(onlyDone.model.phase == .loaded)
        #expect(onlyDone.model.emptyState == nil)
        #expect(["해볼 것 0", "해볼 것 0개"].contains(onlyDone.model.todoHeader))
        #expect(onlyDone.model.todoRows.isEmpty)
        #expect(["해본 것 2", "해본 것 2개"].contains(onlyDone.model.doneHeader))
        #expect(onlyDone.model.isDoneExpanded == true)
        #expect(onlyDone.model.doneRows.map(\.id) == ["done_1", "done_2"])
    }

    @Test("MY-06 V7 해보기 탭 처음 보임 → todo 첫 쪽 1번 / 서재 탭에 갔다 돌아옴 → 1번 더 / 당겨서 새로 고침 → 1번 더")
    func reloadsFirstPageWhenShownAndOnPull() async throws {
        let api = FakeActionsAPI(
            todo: [.success(Fixtures.page(Fixtures.todos(from: 1, count: 3), todo: 3, done: 0))]
        )
        let harness = ActionListHarness(actionsAPI: api)

        // 처음 보임
        await harness.model.appear()

        #expect(api.listCalls(.todo) == [ActionListCall(status: .todo, bookId: nil, cursor: nil, limit: 20)])

        // 서재 탭에 갔다 돌아옴
        await harness.model.appear()

        #expect(api.listCalls(.todo).count == 2)
        #expect(api.listCalls(.todo).last == ActionListCall(status: .todo, bookId: nil, cursor: nil, limit: 20))

        // 당겨서 새로 고침
        await harness.model.refresh()

        #expect(api.listCalls(.todo).count == 3)
        #expect(api.listCalls(.todo).last == ActionListCall(status: .todo, bookId: nil, cursor: nil, limit: 20))
        #expect(harness.model.todoRows.map(\.id) == ["act_1", "act_2", "act_3"])
    }

    @Test("MY-06 V8 목록 연결 실패 → \"해보기를 불러오지 못했어요\", 다시 해 보기에 200 → 줄")
    func showsLoadErrorAndRetries() async throws {
        let items = Fixtures.todos(from: 1, count: 3)
        let api = FakeActionsAPI(todo: [
            .failure(Fixtures.offline),
            .success(Fixtures.page(items, todo: 3, done: 0)),
        ])
        let harness = ActionListHarness(actionsAPI: api)

        await harness.model.appear()

        #expect(harness.model.phase == .failed)
        #expect(harness.model.todoRows.isEmpty)
        #expect(
            harness.model.failure
                == ActionListModel.Message(title: "해보기를 불러오지 못했어요", detail: "잠시 뒤에 다시 해 주세요"))
        #expect(harness.model.emptyState == nil)

        // 다시 해 보기에 200
        await harness.model.retry()

        #expect(api.listCalls(.todo).count == 2)
        #expect(harness.model.phase == .loaded)
        #expect(harness.model.todoRows.map(\.id) == items.map(\.id))
        #expect(harness.model.failure == nil)
    }
}
