import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct ActionDeleteUndoTests {
    private typealias Fixtures = ActionListFixtures

    private static let restoreExpired = APIError.server(
        status: 410, code: "RESTORE_EXPIRED", message: "되돌릴 수 있는 시간이 지났어요")
    private static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "찾을 수 없어요")

    /// 해볼 것 act_1~3, 해본 것 done_1~4, counts {todo: 3, done: 4}.
    private static func threeTodoFourDone(
        deletes: [Result<Void, APIError>] = [],
        restores: [Result<Action, APIError>] = []
    ) -> FakeActionsAPI {
        FakeActionsAPI(
            todo: [.success(Fixtures.page(Fixtures.todos(from: 1, count: 3), todo: 3, done: 4))],
            done: [.success(Fixtures.page(Fixtures.dones(from: 1, count: 4), todo: 3, done: 4))],
            deletes: deletes,
            restores: restores
        )
    }

    @Test("MY-09 V9 밀어서 삭제 → DELETE /actions/{id} 1번, 204 → 줄 없음, \"해볼 것 2\", 띠 \"해보기를 지웠어요\"")
    func deleteRemovesRowAndShowsUndo() async throws {
        let api = Self.threeTodoFourDone()
        let harness = ActionDeleteUndoHarness(actionsAPI: api)

        await harness.model.appear()
        try #require(harness.model.todoRows.map(\.id) == ["act_1", "act_2", "act_3"])

        await harness.model.delete(id: "act_2")

        #expect(api.deleteCalls == ["act_2"])
        #expect(harness.model.todoRows.map(\.id) == ["act_1", "act_3"])
        #expect(["해볼 것 2", "해볼 것 2개"].contains(harness.model.todoHeader))
        #expect(harness.model.bannerText == "해보기를 지웠어요")
        #expect(harness.model.canUndo == true)
    }

    @Test("MY-09 V9b 해본 것 줄(counts {todo: 3, done: 4}) 삭제 204 → \"해본 것 3\", \"해볼 것 3\" 그대로")
    func deleteDoneRowDecrementsDoneCount() async throws {
        let api = Self.threeTodoFourDone()
        let harness = ActionDeleteUndoHarness(actionsAPI: api)

        await harness.model.appear()
        await harness.model.expandDone()
        try #require(harness.model.doneRows.map(\.id) == ["done_1", "done_2", "done_3", "done_4"])

        await harness.model.delete(id: "done_2")

        #expect(api.deleteCalls == ["done_2"])
        #expect(harness.model.doneRows.map(\.id) == ["done_1", "done_3", "done_4"])
        #expect(["해본 것 3", "해본 것 3개"].contains(harness.model.doneHeader))
        #expect(["해볼 것 3", "해볼 것 3개"].contains(harness.model.todoHeader))
        #expect(harness.model.todoRows.map(\.id) == ["act_1", "act_2", "act_3"])
        #expect(harness.model.bannerText == "해보기를 지웠어요")
    }

    @Test(
        "MY-09 V10 실행 취소 → POST …/restore 1번, 200 → todo 첫 쪽 1번 더, 그 줄이 있음 / 410 RESTORE_EXPIRED → 띠 \"되살리지 못했어요\", 줄 없음"
    )
    func undoRestoresOrReportsExpired() async throws {
        let todos = Fixtures.todos(from: 1, count: 3)
        let api = FakeActionsAPI(
            todo: [
                .success(Fixtures.page(todos, todo: 3, done: 0)),
                .success(Fixtures.page(todos, todo: 3, done: 0)),
            ],
            restores: [.success(todos[1])]
        )
        let harness = ActionDeleteUndoHarness(actionsAPI: api)

        await harness.model.appear()
        await harness.model.delete(id: "act_2")
        try #require(harness.model.todoRows.map(\.id) == ["act_1", "act_3"])
        try #require(api.listCalls(.todo).count == 1)

        await harness.model.undo()

        #expect(api.restoreCalls == ["act_2"])
        #expect(api.listCalls(.todo).count == 2)
        #expect(api.listCalls(.todo).last == ActionListCall(status: .todo, bookId: nil, cursor: nil, limit: 20))
        #expect(harness.model.todoRows.map(\.id) == ["act_1", "act_2", "act_3"])
        #expect(["해볼 것 3", "해볼 것 3개"].contains(harness.model.todoHeader))

        // 410 RESTORE_EXPIRED
        let expiredAPI = FakeActionsAPI(
            todo: [.success(Fixtures.page(todos, todo: 3, done: 0))],
            restores: [.failure(Self.restoreExpired)]
        )
        let expired = ActionDeleteUndoHarness(actionsAPI: expiredAPI)

        await expired.model.appear()
        await expired.model.delete(id: "act_2")
        await expired.model.undo()

        #expect(expiredAPI.restoreCalls == ["act_2"])
        #expect(expired.model.bannerText == "되살리지 못했어요")
        #expect(!expired.model.todoRows.map(\.id).contains("act_2"))
    }

    @Test("MY-09 V10b restore 연결 실패 → 띠 \"되살리지 못했어요\", 고정 시계로 2초 지남 → 띠 없음. 대조군: 1초 → 띠 있음")
    func restoreFailureBannerHidesAfterTwoSeconds() async throws {
        let api = FakeActionsAPI(
            todo: [.success(Fixtures.page(Fixtures.todos(from: 1, count: 3), todo: 3, done: 0))],
            restores: [.failure(Fixtures.offline)]
        )
        let harness = ActionDeleteUndoHarness(actionsAPI: api)

        await harness.model.appear()
        await harness.model.delete(id: "act_2")
        await harness.waitForSleeps(1)
        let sleepsAfterDelete = harness.clock.sleepCallCount

        await harness.model.undo()

        #expect(api.restoreCalls == ["act_2"])
        #expect(harness.model.bannerText == "되살리지 못했어요")
        #expect(!harness.model.todoRows.map(\.id).contains("act_2"))
        await harness.waitForSleeps(sleepsAfterDelete + 1)

        // 대조군: 1초
        await harness.advance(by: .seconds(1))

        #expect(harness.model.bannerText == "되살리지 못했어요")

        // 2초
        await harness.advance(by: .seconds(1)) { harness.model.bannerText == nil }

        #expect(harness.model.bannerText == nil)
    }

    @Test("MY-09 V11 고정 시계로 4초 지남 → 띠 없음, restore 0번. 대조군: 3초 → 띠 있음")
    func undoBannerHidesAfterFourSeconds() async throws {
        let api = Self.threeTodoFourDone()
        let harness = ActionDeleteUndoHarness(actionsAPI: api)

        await harness.model.appear()
        await harness.model.delete(id: "act_2")
        try #require(harness.model.bannerText == "해보기를 지웠어요")
        await harness.waitForSleeps(1)

        // 대조군: 3초
        await harness.advance(by: .seconds(3))

        #expect(harness.model.bannerText == "해보기를 지웠어요")
        #expect(harness.model.canUndo == true)

        // 4초
        await harness.advance(by: .seconds(1)) { harness.model.bannerText == nil }

        #expect(harness.model.bannerText == nil)
        #expect(harness.model.canUndo == false)
        #expect(api.restoreCalls.isEmpty)
        #expect(!harness.model.todoRows.map(\.id).contains("act_2"))
    }

    @Test("MY-09 V12 A를 지우고 바로 B를 지움 → 띠 하나, 실행 취소 → restore가 B에만 1번, A에는 0번")
    func undoTargetsLastDeleted() async throws {
        let api = Self.threeTodoFourDone()
        let harness = ActionDeleteUndoHarness(actionsAPI: api)

        await harness.model.appear()

        await harness.model.delete(id: "act_1")
        await harness.model.delete(id: "act_2")

        #expect(api.deleteCalls == ["act_1", "act_2"])
        #expect(harness.model.todoRows.map(\.id) == ["act_3"])
        #expect(harness.model.bannerText == "해보기를 지웠어요")
        #expect(harness.model.canUndo == true)

        await harness.model.undo()

        #expect(api.restoreCalls == ["act_2"])
        #expect(api.restoreCalls.filter { $0 == "act_1" }.isEmpty)
    }

    @Test(
        "MY-09 V13 DELETE 연결 실패 → 줄 되돌아옴, \"지우지 못했어요. 다시 해 주세요\", 띠 없음 / DELETE 404 → 줄 없음, 띠 없음"
    )
    func deleteFailureRestoresRowAndNotFoundRemoves() async throws {
        let api = Self.threeTodoFourDone(deletes: [.failure(Fixtures.offline)])
        let harness = ActionDeleteUndoHarness(actionsAPI: api)

        await harness.model.appear()
        await harness.model.delete(id: "act_2")

        #expect(api.deleteCalls == ["act_2"])
        #expect(harness.model.todoRows.map(\.id) == ["act_1", "act_2", "act_3"])
        #expect(["해볼 것 3", "해볼 것 3개"].contains(harness.model.todoHeader))
        #expect(harness.model.bannerText == "지우지 못했어요. 다시 해 주세요")
        #expect(harness.model.canUndo == false)

        // DELETE 404
        let missingAPI = Self.threeTodoFourDone(deletes: [.failure(Self.notFound)])
        let missing = ActionDeleteUndoHarness(actionsAPI: missingAPI)

        await missing.model.appear()
        await missing.model.delete(id: "act_2")

        #expect(missingAPI.deleteCalls == ["act_2"])
        #expect(missing.model.todoRows.map(\.id) == ["act_1", "act_3"])
        #expect(missing.model.bannerText == nil)
        #expect(missing.model.canUndo == false)
    }

    @Test("MY-09 V13b DELETE 500 → 줄 되돌아옴, \"지우지 못했어요. 다시 해 주세요\", 띠 없음")
    func deleteServerErrorRestoresRow() async throws {
        let api = Self.threeTodoFourDone(deletes: [.failure(Fixtures.serverError)])
        let harness = ActionDeleteUndoHarness(actionsAPI: api)

        await harness.model.appear()
        await harness.model.delete(id: "act_2")

        #expect(api.deleteCalls == ["act_2"])
        #expect(harness.model.todoRows.map(\.id) == ["act_1", "act_2", "act_3"])
        #expect(["해볼 것 3", "해볼 것 3개"].contains(harness.model.todoHeader))
        #expect(harness.model.bannerText == "지우지 못했어요. 다시 해 주세요")
        #expect(harness.model.canUndo == false)
    }
}
