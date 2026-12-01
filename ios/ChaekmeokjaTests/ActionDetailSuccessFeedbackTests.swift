import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 해보기 상세 "해봤어요"의 success 햅틱(SEO-228). 햅틱은 `successFeedbackCount`가 늘 때 난다.
@Suite
@MainActor
struct ActionDetailSuccessFeedbackTests {
    private typealias Fixtures = ActionListFixtures

    @Test(
        "SEO-228 V8 해볼 것에서 \"해봤어요\" → PATCH done 200 → successFeedbackCount 0에서 1. 대조군: \"해볼 것으로 되돌리기\" 200 → 1 그대로, 다시 \"해봤어요\" → 2"
    )
    func markDoneCountsOnce() async throws {
        let api = FakeActionsAPI(
            todo: [],
            updates: [
                .success(Fixtures.done("act_1", content: "오늘 2분만 읽기")),
                .success(Fixtures.todo("act_1", content: "오늘 2분만 읽기")),
                .success(Fixtures.done("act_1", content: "오늘 2분만 읽기")),
            ],
            details: [.success(Fixtures.todo("act_1", content: "오늘 2분만 읽기"))]
        )
        let harness = ActionDetailHarness(actionsAPI: api)
        await harness.model.onAppear()
        try #require(harness.model.statusButtonTitle == "해봤어요")
        #expect(harness.model.successFeedbackCount == 0)

        await harness.model.toggleStatus()

        #expect(api.updateCalls == [ActionUpdateCall(id: "act_1", content: nil, status: .done)])
        #expect(harness.model.successFeedbackCount == 1)

        // 대조군: 되돌리기는 햅틱이 없다.
        await harness.model.toggleStatus()

        #expect(api.updateCalls.last == ActionUpdateCall(id: "act_1", content: nil, status: .todo))
        #expect(harness.model.statusButtonTitle == "해봤어요")
        #expect(harness.model.successFeedbackCount == 1)

        await harness.model.toggleStatus()

        #expect(api.updateCalls.count == 3)
        #expect(harness.model.successFeedbackCount == 2)
    }

    @Test(
        "SEO-228 V8 \"해봤어요\" PATCH가 오프라인으로 실패 → successFeedbackCount 0 그대로, 상태 실패 문구 있음. 대조군: 같은 화면 다음 시도 200 → 1"
    )
    func failureDoesNotCount() async throws {
        let api = FakeActionsAPI(
            todo: [],
            updates: [
                .failure(Fixtures.offline),
                .success(Fixtures.done("act_1", content: "오늘 2분만 읽기")),
            ],
            details: [.success(Fixtures.todo("act_1", content: "오늘 2분만 읽기"))]
        )
        let harness = ActionDetailHarness(actionsAPI: api)
        await harness.model.onAppear()

        await harness.model.toggleStatus()

        #expect(api.updateCalls.count == 1)
        #expect(harness.model.statusError != nil)
        #expect(harness.model.successFeedbackCount == 0)

        // 대조군: 성공하면 는다.
        await harness.model.toggleStatus()

        #expect(api.updateCalls.count == 2)
        #expect(harness.model.successFeedbackCount == 1)
    }
}
