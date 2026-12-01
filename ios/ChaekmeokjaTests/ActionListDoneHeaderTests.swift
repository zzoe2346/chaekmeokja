import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 해보기 탭 해본 것 칸: 소제목 "해본 것"은 카드 밖 `DSSectionHeader`, 펼침 줄은 "N개 보기"/"접기"(SEO-252).
@Suite
@MainActor
struct ActionListDoneHeaderTests {
    private typealias Fixtures = ActionListFixtures

    @Test(
        """
        SEO-252 V18 해본 것 4개 → 펼침 줄 "4개 보기" / 펼치면 "접기" / 접으면 "4개 보기". \
        대조군: 해본 것 2개면 "2개 보기"
        """
    )
    func doneToggleText() async throws {
        let api = FakeActionsAPI(
            todo: [.success(Fixtures.page(Fixtures.todos(from: 1, count: 3), todo: 3, done: 4))],
            done: [.success(Fixtures.page(Fixtures.dones(from: 1, count: 4), todo: 3, done: 4))]
        )
        let harness = ActionListHarness(actionsAPI: api)
        await harness.model.appear()
        let model = harness.model

        #expect(model.isDoneExpanded == false)
        #expect(model.doneToggleText == "4개 보기")

        await model.expandDone()
        #expect(model.isDoneExpanded == true)
        #expect(model.doneToggleText == "접기")

        model.collapseDone()
        #expect(model.isDoneExpanded == false)
        #expect(model.doneToggleText == "4개 보기")

        // 대조군: 개수를 따라간다.
        let two = ActionListHarness(
            actionsAPI: FakeActionsAPI(
                todo: [.success(Fixtures.page(Fixtures.todos(from: 1, count: 1), todo: 1, done: 2))]
            )
        )
        await two.model.appear()
        #expect(two.model.doneToggleText == "2개 보기")
    }

    @Test(
        """
        SEO-252 V21 ActionListView 해본 것 칸 → DSSectionHeader( 식에 .actionListDoneSection, \
        isDoneExpanded를 쓰는 DSDisclosureRow( 식 이름이 model.doneToggleText이고 .actionListDoneSection 없음. \
        대조군: 같은 읽기가 옛 펼침 줄에서 .actionListDoneSection을 찾음
        """
    )
    func doneSectionUsesSectionHeader() throws {
        let code = try SectionHeaderSource.code("Actions/ActionListView.swift")
        let headers = MovedCopy.calls(named: "DSSectionHeader", in: code)
        #expect(headers.contains { $0.contains(".actionListDoneSection") }, "\(headers)")

        let rows = MovedCopy.calls(named: "DSDisclosureRow", in: code).filter { $0.contains("isDoneExpanded") }
        #expect(rows.count == 1)
        #expect(rows.allSatisfy { $0.contains("model.doneToggleText") }, "\(rows)")
        #expect(rows.allSatisfy { !$0.contains(".actionListDoneSection") }, "\(rows)")

        // 대조군
        let old = """
            DSDisclosureRow(
                String(localized: .actionListDoneSection),
                count: model.doneCountText,
                isExpanded: model.isDoneExpanded
            ) { toggle() }
            """
        let oldRows = MovedCopy.calls(named: "DSDisclosureRow", in: old).filter { $0.contains("isDoneExpanded") }
        #expect(oldRows.count == 1)
        #expect(oldRows.allSatisfy { $0.contains(".actionListDoneSection") })
    }
}
