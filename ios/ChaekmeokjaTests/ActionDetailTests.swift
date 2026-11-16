import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct ActionDetailTests {
    private typealias Fixtures = ActionListFixtures

    /// 해볼 것 act_1~3, counts {todo: 3, done: 0}인 해보기 탭 목록과, act_2 상세를 함께 돌려주는 가짜.
    private static func listAndDetailAPI(deletes: [Result<Void, APIError>] = []) -> FakeActionsAPI {
        FakeActionsAPI(
            todo: [.success(Fixtures.page(Fixtures.todos(from: 1, count: 3), todo: 3, done: 0))],
            deletes: deletes,
            details: [.success(Fixtures.todo("act_2", content: "책상 위를 비우기"))]
        )
    }

    @Test(
        "MY-07 V14 todo 상세 → 머리 \"해볼 것\", 문구, \"10월 24일에 저장했어요\", 출처 카드에 문장과 \"[책 제목] 132쪽\", 버튼 \"해봤어요\" / done → 머리 \"해본 것\", \"M월 d일에 해봤어요\", 버튼 \"해볼 것으로 되돌리기\" / 출처 page null → \"[책 제목]\""
    )
    func showsTodoAndDoneDetail() async throws {
        let sources = [
            Fixtures.source(highlightId: "hl_1", text: "작은 습관이 큰 차이를 만든다", page: 132, bookTitle: "아주 작은 습관의 힘"),
            Fixtures.source(highlightId: "hl_2", text: "환경이 행동을 만든다", page: nil, bookTitle: "아주 작은 습관의 힘"),
        ]
        let api = FakeActionsAPI(
            todo: [],
            details: [
                .success(
                    Fixtures.todo(
                        "act_1", content: "오늘 2분만 읽기", savedAt: Fixtures.date("2026-10-24T12:00:00+09:00"),
                        sources: sources))
            ]
        )
        let harness = ActionDetailHarness(id: "act_1", actionsAPI: api)

        await harness.model.onAppear()

        #expect(api.detailCalls == ["act_1"])
        #expect(harness.model.phase == .loaded)
        #expect(harness.model.header == "해볼 것")
        #expect(harness.model.content == "오늘 2분만 읽기")
        #expect(harness.model.dateText == "10월 24일에 저장했어요")
        #expect(harness.model.sourceCards.count == 2)
        #expect(harness.model.sourceCards[0].text == "작은 습관이 큰 차이를 만든다")
        #expect(
            harness.model.sourceCards[0].label == "아주 작은 습관의 힘 132쪽"
                || harness.model.sourceCards[0].label == "아주 작은 습관의 힘, 132쪽")
        #expect(harness.model.sourceCards[0].isSelectable == true)
        #expect(harness.model.statusButtonTitle == "해봤어요")
        #expect(harness.model.isStatusButtonEnabled == true)

        // 출처 page null → 제목만
        #expect(harness.model.sourceCards[1].text == "환경이 행동을 만든다")
        #expect(harness.model.sourceCards[1].label == "아주 작은 습관의 힘")

        // done
        let doneAPI = FakeActionsAPI(
            todo: [],
            details: [
                .success(
                    Fixtures.done(
                        "act_3", content: "산책하며 생각하기",
                        savedAt: Fixtures.date("2026-10-01T12:00:00+09:00"),
                        doneAt: Fixtures.date("2026-11-05T12:00:00+09:00")))
            ]
        )
        let done = ActionDetailHarness(id: "act_3", actionsAPI: doneAPI)

        await done.model.onAppear()

        #expect(doneAPI.detailCalls == ["act_3"])
        #expect(done.model.header == "해본 것")
        #expect(done.model.content == "산책하며 생각하기")
        #expect(done.model.dateText == "11월 5일에 해봤어요")
        #expect(done.model.statusButtonTitle == "해볼 것으로 되돌리기")
    }

    @Test(
        "MY-07 V14b savedAt 2026-10-23T16:00:00Z, 시간대 Asia/Seoul → \"10월 24일에 저장했어요\" / 시간대 UTC → \"10월 23일에 저장했어요\" / 고정 시계 2026년, savedAt 2025-12-30T03:00:00Z → \"2025년 12월 30일에 저장했어요\""
    )
    func dateTextFollowsTimeZoneAndYear() async throws {
        func api(savedAt: String) -> FakeActionsAPI {
            FakeActionsAPI(
                todo: [], details: [.success(Fixtures.todo("act_1", savedAt: Fixtures.date(savedAt)))])
        }

        let seoul = ActionDetailHarness(actionsAPI: api(savedAt: "2026-10-23T16:00:00Z"), timeZone: Fixtures.seoul)
        await seoul.model.onAppear()
        #expect(seoul.model.dateText == "10월 24일에 저장했어요")

        let utc = ActionDetailHarness(
            actionsAPI: api(savedAt: "2026-10-23T16:00:00Z"), now: Fixtures.date("2026-11-08T01:00:00Z"),
            timeZone: ActionDetailFixtures.utc)
        await utc.model.onAppear()
        #expect(utc.model.dateText == "10월 23일에 저장했어요")

        let lastYear = ActionDetailHarness(
            actionsAPI: api(savedAt: "2025-12-30T03:00:00Z"), now: Fixtures.now, timeZone: Fixtures.seoul)
        await lastYear.model.onAppear()
        #expect(lastYear.model.dateText == "2025년 12월 30일에 저장했어요")
    }

    @Test(
        "MY-07 V15 출처 deleted: true → \"지운 문장\", 그 카드를 눌러도 경로에 더하지 않음. 대조군: deleted: false 카드 → 경로에 .highlight(highlightId)"
    )
    func deletedSourceIsNotSelectable() async throws {
        let api = FakeActionsAPI(
            todo: [],
            details: [
                .success(
                    Fixtures.todo(
                        "act_1",
                        sources: [
                            Fixtures.source(highlightId: nil, text: nil, page: 7, bookTitle: "데미안", deleted: true),
                            Fixtures.source(highlightId: "hl_3", text: "새는 알에서 나오려고 투쟁한다", page: 8, bookTitle: "데미안"),
                        ]))
            ]
        )
        let harness = ActionDetailHarness(actionsAPI: api)

        await harness.model.onAppear()
        try #require(harness.model.sourceCards.count == 2)

        #expect(harness.model.sourceCards[0].text == "지운 문장")
        #expect(harness.model.sourceCards[0].label == "데미안 7쪽" || harness.model.sourceCards[0].label == "데미안, 7쪽")
        #expect(harness.model.sourceCards[0].isDeleted == true)
        #expect(harness.model.sourceCards[0].isSelectable == false)

        harness.model.selectSource(at: 0)

        #expect(harness.recorder.routes.isEmpty)

        // 대조군: deleted: false
        #expect(harness.model.sourceCards[1].isDeleted == false)
        #expect(harness.model.sourceCards[1].isSelectable == true)

        harness.model.selectSource(at: 1)

        #expect(harness.recorder.routes == [AppRoute.highlight("hl_3")])
        #expect(harness.recorder.routes.last?.screen == .highlight)
        #expect(harness.recorder.routes.last?.id == "hl_3")
    }

    @Test("MY-07 V16 상세 404 → \"이 해보기를 찾을 수 없어요\"")
    func notFoundShowsMessage() async throws {
        let api = FakeActionsAPI(todo: [], details: [.failure(ActionDetailFixtures.notFound)])
        let harness = ActionDetailHarness(id: "act_9", actionsAPI: api)

        await harness.model.onAppear()

        #expect(api.detailCalls == ["act_9"])
        #expect(harness.model.phase == .notFound)
        #expect(harness.model.notFoundMessage == "이 해보기를 찾지 못했어요")

        // 대조군: 200 → 찾음
        let found = ActionDetailHarness(
            actionsAPI: FakeActionsAPI(todo: [], details: [.success(Fixtures.todo("act_1"))]))
        await found.model.onAppear()
        #expect(found.model.phase == .loaded)
        #expect(found.model.notFoundMessage == nil)

        // 대조군: 500 → 찾을 수 없음이 아님
        let failed = ActionDetailHarness(
            actionsAPI: FakeActionsAPI(todo: [], details: [.failure(Fixtures.serverError)]))
        await failed.model.onAppear()
        #expect(failed.model.phase == .failed)
        #expect(failed.model.notFoundMessage == nil)
    }

    @Test(
        "MY-08 V17 문구 고치기: \"  새 문구  \" → PATCH 본문 {content: \"새 문구\"}, status 키 없음, 200 → 새 문구 / 공백만 → 저장 꺼짐 / actionContentMaxLength(5로 둠) 5자 → 켜짐, 6자 → 꺼짐 / 422 → 서버 message, 입력 그대로"
    )
    func editsContent() async throws {
        let api = FakeActionsAPI(
            todo: [],
            updates: [.success(Fixtures.todo("act_1", content: "새 문구"))],
            details: [.success(Fixtures.todo("act_1", content: "오늘 2분만 읽기"))]
        )
        let harness = ActionDetailHarness(actionsAPI: api, contentMaxLength: 5)

        await harness.model.onAppear()
        #expect(harness.model.isEditing == false)

        harness.model.startEditing()
        #expect(harness.model.isEditing == true)

        // 공백만 → 꺼짐
        harness.model.editText = "   "
        #expect(harness.model.canSaveEdit == false)

        // 5자 → 켜짐, 6자 → 꺼짐
        harness.model.editText = "다섯글자요"
        #expect(harness.model.canSaveEdit == true)
        harness.model.editText = "여섯글자예요"
        #expect(harness.model.canSaveEdit == false)

        // "  새 문구  " → 앞뒤 공백을 지워 보냄
        harness.model.editText = "  새 문구  "
        #expect(harness.model.canSaveEdit == true)

        await harness.model.saveEdit()

        #expect(api.updateCalls == [ActionUpdateCall(id: "act_1", content: "새 문구", status: nil)])
        #expect(harness.model.content == "새 문구")
        #expect(harness.model.isEditing == false)
        #expect(harness.model.editError == nil)

        // 422 → 서버 message, 입력 그대로
        let invalidAPI = FakeActionsAPI(
            todo: [],
            updates: [.failure(ActionDetailFixtures.validation)],
            details: [.success(Fixtures.todo("act_1", content: "오늘 2분만 읽기"))]
        )
        let invalid = ActionDetailHarness(actionsAPI: invalidAPI, contentMaxLength: 5)

        await invalid.model.onAppear()
        invalid.model.startEditing()
        invalid.model.editText = "새 문구"
        await invalid.model.saveEdit()

        #expect(invalidAPI.updateCalls == [ActionUpdateCall(id: "act_1", content: "새 문구", status: nil)])
        #expect(invalid.model.editError == "해보기는 5자까지 쓸 수 있어요")
        #expect(invalid.model.isEditing == true)
        #expect(invalid.model.editText == "새 문구")
        #expect(invalid.model.content == "오늘 2분만 읽기")
    }

    @Test("MY-08 V17b PATCH {content} 연결 실패 → \"인터넷에 연결되어 있지 않아요\", 입력 그대로, 저장 다시 켜짐")
    func editOfflineKeepsInput() async throws {
        let api = FakeActionsAPI(
            todo: [],
            updates: [.failure(Fixtures.offline)],
            details: [.success(Fixtures.todo("act_1", content: "오늘 2분만 읽기"))]
        )
        let harness = ActionDetailHarness(actionsAPI: api, contentMaxLength: 200)

        await harness.model.onAppear()
        harness.model.startEditing()
        harness.model.editText = "새 문구"
        await harness.model.saveEdit()

        #expect(api.updateCalls.count == 1)
        #expect(harness.model.editError == "인터넷에 연결되어 있지 않아요")
        #expect(harness.model.isEditing == true)
        #expect(harness.model.editText == "새 문구")
        #expect(harness.model.canSaveEdit == true)
        #expect(harness.model.content == "오늘 2분만 읽기")
    }

    @Test(
        "MY-08 V18 \"해봤어요\" → PATCH {status: \"done\"}, 200 → 머리 \"해본 것\", 버튼 \"해볼 것으로 되돌리기\" / 다시 누름 → {status: \"todo\"}. 응답 전 두 번 누름 → PATCH 1번"
    )
    func togglesStatus() async throws {
        let api = FakeActionsAPI(
            todo: [],
            updates: [
                .success(Fixtures.done("act_1", content: "오늘 2분만 읽기")),
                .success(Fixtures.todo("act_1", content: "오늘 2분만 읽기")),
            ],
            details: [.success(Fixtures.todo("act_1", content: "오늘 2분만 읽기"))]
        )
        let harness = ActionDetailHarness(actionsAPI: api)

        await harness.model.onAppear()
        try #require(harness.model.statusButtonTitle == "해봤어요")

        await harness.model.toggleStatus()

        #expect(api.updateCalls == [ActionUpdateCall(id: "act_1", content: nil, status: .done)])
        #expect(harness.model.header == "해본 것")
        #expect(harness.model.statusButtonTitle == "해볼 것으로 되돌리기")

        // 다시 누름 → todo
        await harness.model.toggleStatus()

        #expect(api.updateCalls.count == 2)
        #expect(api.updateCalls.last == ActionUpdateCall(id: "act_1", content: nil, status: .todo))
        #expect(harness.model.header == "해볼 것")
        #expect(harness.model.statusButtonTitle == "해봤어요")

        // 응답 전 두 번 누름 → PATCH 1번
        let heldAPI = FakeActionsAPI(
            todo: [],
            updates: [.success(Fixtures.done("act_1"))],
            details: [.success(Fixtures.todo("act_1"))],
            holdUpdates: true
        )
        let held = ActionDetailHarness(actionsAPI: heldAPI)
        await held.model.onAppear()

        let first = Task { await held.model.toggleStatus() }
        await held.waitForUpdateCalls(1)
        #expect(held.model.isStatusButtonEnabled == false)

        let second = Task { await held.model.toggleStatus() }
        await held.waitForUpdateCalls(2)

        #expect(heldAPI.updateCalls.count == 1)

        heldAPI.releaseUpdates()
        await first.value
        await second.value

        #expect(heldAPI.updateCalls == [ActionUpdateCall(id: "act_1", content: nil, status: .done)])
        #expect(held.model.isStatusButtonEnabled == true)
        #expect(held.model.header == "해본 것")
    }

    @Test("MY-09 V19 상세의 삭제 → DELETE 1번, 204 → 앞 화면으로 돌아감, 그 화면에 띠")
    func deleteReturnsAndShowsUndoOnPreviousScreen() async throws {
        let api = Self.listAndDetailAPI()
        let list = ActionDeleteUndoHarness(actionsAPI: api)

        await list.model.appear()
        try #require(list.model.todoRows.map(\.id) == ["act_1", "act_2", "act_3"])

        list.model.open(id: "act_2")
        try #require(list.model.path == [AppRoute.action("act_2")])

        let detail = ActionDetailHarness(
            id: "act_2",
            actionsAPI: api,
            onDeleted: { id in list.model.actionDeletedElsewhere(id: id) }
        )
        await detail.model.onAppear()
        try #require(detail.model.phase == .loaded)

        await detail.model.delete()

        #expect(api.deleteCalls == ["act_2"])
        #expect(detail.recorder.deletedIDs == ["act_2"])
        // 앞 화면으로 돌아감
        #expect(list.model.path.isEmpty)
        // 앞 화면에 띠
        #expect(list.model.bannerText == "해보기를 지웠어요")
        #expect(list.model.canUndo == true)
        #expect(list.model.todoRows.map(\.id) == ["act_1", "act_3"])
        #expect(list.model.todoHeader == "해볼 것 2개")
    }

    @Test("MY-09 V19b 상세의 삭제 DELETE 500 → 상세에 그대로, \"지우지 못했어요. 다시 해 주세요\", 앞 화면에 띠 없음")
    func deleteFailureStaysOnDetail() async throws {
        let api = Self.listAndDetailAPI(deletes: [.failure(Fixtures.serverError)])
        let list = ActionDeleteUndoHarness(actionsAPI: api)

        await list.model.appear()
        list.model.open(id: "act_2")
        try #require(list.model.path == [AppRoute.action("act_2")])

        let detail = ActionDetailHarness(
            id: "act_2",
            actionsAPI: api,
            onDeleted: { id in list.model.actionDeletedElsewhere(id: id) }
        )
        await detail.model.onAppear()

        await detail.model.delete()

        #expect(api.deleteCalls == ["act_2"])
        #expect(detail.model.phase == .loaded)
        #expect(detail.model.content == "책상 위를 비우기")
        #expect(detail.model.deleteError == "지우지 못했어요. 다시 해 주세요")
        #expect(detail.recorder.deletedIDs.isEmpty)
        #expect(list.model.path == [AppRoute.action("act_2")])
        #expect(list.model.bannerText == nil)
        #expect(list.model.canUndo == false)
        #expect(list.model.todoRows.map(\.id) == ["act_1", "act_2", "act_3"])
        #expect(list.model.todoHeader == "해볼 것 3개")
    }

    @Test("MY-07 V33 ④의 S13에서 해보기 줄 누름 → 경로 끝 .action(그 id)")
    func highlightDetailActionRowPushesAction() async throws {
        let api = FakeActionsAPI(
            todo: [.success(Fixtures.page(Fixtures.todos(from: 1, count: 3), todo: 3, done: 0))],
            details: [.success(Fixtures.todo("act_1", sources: [Fixtures.source(highlightId: "hl_1")]))]
        )
        let list = ActionListHarness(actionsAPI: api)
        await list.model.appear()

        // 해보기 탭: S14 → S18
        list.model.open(id: "act_1")
        #expect(list.model.path == [AppRoute.action("act_1")])

        // S18 출처 카드 → S13
        let detail = ActionDetailHarness(
            id: "act_1", actionsAPI: api, openRoute: { route in list.model.path.append(route) })
        await detail.model.onAppear()
        detail.model.selectSource(at: 0)
        #expect(list.model.path == [AppRoute.action("act_1"), AppRoute.highlight("hl_1")])

        // S13 해보기 줄 → S18
        let highlight = HighlightDetailHarness(
            id: "hl_1",
            api: FakeHighlightDetailAPI(
                detail: .success(
                    HighlightDetailFixtures.detail(
                        id: "hl_1",
                        actions: [
                            HighlightAction(id: "act_1", content: "해보기 act_1", status: "todo"),
                            HighlightAction(id: "act_7", content: "책상 위를 비우기", status: "done"),
                        ]))),
            onSelectAction: { id in list.model.path.append(.action(id)) }
        )
        await highlight.model.onAppear()
        #expect(highlight.model.canSelectAction == true)

        highlight.model.selectAction(id: "act_7")

        #expect(list.model.path.last == AppRoute.action("act_7"))
        #expect(list.model.path.last?.screen == .action)
        #expect(list.model.path.last?.id == "act_7")
        #expect(list.model.path.count == 3)
    }
}
