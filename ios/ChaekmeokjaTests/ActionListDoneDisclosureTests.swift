import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 해보기 탭 목록 끝 "해본 것" 펼침 줄(SEO-228).
@Suite
@MainActor
struct ActionListDoneDisclosureTests {
    private typealias Fixtures = ActionListFixtures

    @Test(
        "SEO-228 V4 해본 것 4개 → 개수 \"4개\", 접근성 값 \"접힘\" / 펼침 → \"펼침\", 줄 4개 / 다시 누르면 \"접힘\", 줄이 접힌다"
    )
    func doneRowExpandsAndCollapses() async throws {
        let api = FakeActionsAPI(
            todo: [.success(Fixtures.page(Fixtures.todos(from: 1, count: 3), todo: 3, done: 4))],
            done: [.success(Fixtures.page(Fixtures.dones(from: 1, count: 4), todo: 3, done: 4))]
        )
        let harness = ActionListHarness(actionsAPI: api)
        await harness.model.appear()
        let model = harness.model

        #expect(model.doneCountText == "4개")
        #expect(model.isDoneExpanded == false)
        #expect(model.doneAccessibilityValue == "접힘")

        await model.expandDone()

        #expect(model.isDoneExpanded == true)
        #expect(model.doneAccessibilityValue == "펼침")
        #expect(model.doneRows.count == 4)

        // 다시 누르기: 접힘
        model.collapseDone()

        #expect(model.isDoneExpanded == false)
        #expect(model.doneAccessibilityValue == "접힘")
    }
}
