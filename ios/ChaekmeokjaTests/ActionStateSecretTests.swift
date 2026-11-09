import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct ActionStateSecretTests {
    private typealias Fixtures = ActionListFixtures

    private static let content = "비밀 해보기 문구 하나"
    private static let sourceText = "비밀 출처 문장 본문 하나"
    private static let editedText = "비밀 고친 문구"

    /// 글자 하나에 비밀 값이 들어 있으면 그 값을 돌려준다.
    private static func leaked(_ secrets: [String], in texts: [String]) -> [String] {
        secrets.filter { secret in texts.contains { $0.contains(secret) } }
    }

    /// `String(describing:)`와 `String(reflecting:)` 둘 다.
    private static func descriptions(_ value: Any?) -> [String] {
        [String(describing: value), String(reflecting: value)]
    }

    private static func action(_ id: String) -> Action {
        Fixtures.todo(
            id, content: content,
            sources: [Fixtures.source(highlightId: "hl_1", text: sourceText, page: 132, bookTitle: "아주 작은 습관의 힘")]
        )
    }

    @Test(
        "MY-06 V34 V2·V14·V17 시나리오 뒤 화면 모델 상태와 오류 값의 String(describing:) 중 오류 값 → 해보기 문구와 출처 문장 본문을 포함하지 않는다"
    )
    func errorValuesHaveNoActionContentOrSourceText() async throws {
        var texts: [String] = []

        // V2: 목록 줄을 보이고, 체크 실패와 지우기 실패
        let listAPI = FakeActionsAPI(
            todo: [.success(Fixtures.page([Self.action("act_1")], todo: 1, done: 0))],
            updates: [.failure(Fixtures.serverError)],
            deletes: [.failure(Fixtures.offline)]
        )
        let list = ActionDeleteUndoHarness(actionsAPI: listAPI)
        await list.model.appear()
        try #require(list.model.todoRows.first?.content == Self.content)
        try #require(list.model.todoRows.first?.sourceText?.contains(Self.sourceText) == true)
        await list.model.toggle(id: "act_1")
        try #require(listAPI.updateCalls.count == 1)
        texts += Self.descriptions(list.model.bannerText)
        texts += Self.descriptions(list.model.failure)
        await list.model.delete(id: "act_1")
        try #require(listAPI.deleteCalls == ["act_1"])
        texts += Self.descriptions(list.model.bannerText)
        texts += Self.descriptions(list.model.failure)

        // V14: 상세를 보이고, 상태 바꾸기·지우기 실패
        let detailAPI = FakeActionsAPI(
            todo: [],
            updates: [.failure(Fixtures.serverError)],
            deletes: [.failure(Fixtures.serverError)],
            details: [.success(Self.action("act_1"))]
        )
        let detail = ActionDetailHarness(actionsAPI: detailAPI)
        await detail.model.onAppear()
        try #require(detail.model.content == Self.content)
        try #require(detail.model.sourceCards.first?.text == Self.sourceText)
        await detail.model.toggleStatus()
        try #require(detailAPI.updateCalls.count == 1)
        await detail.model.delete()
        try #require(detailAPI.deleteCalls == ["act_1"])
        texts += Self.descriptions(detail.model.deleteError)
        texts += Self.descriptions(detail.model.editError)

        // V17: 고치기 422와 연결 실패
        let editAPI = FakeActionsAPI(
            todo: [],
            updates: [.failure(ActionDetailFixtures.validation), .failure(Fixtures.offline)],
            details: [.success(Self.action("act_1"))]
        )
        let edit = ActionDetailHarness(actionsAPI: editAPI, contentMaxLength: 200)
        await edit.model.onAppear()
        edit.model.startEditing()
        edit.model.editText = Self.editedText
        await edit.model.saveEdit()
        try #require(editAPI.updateCalls.count == 1)
        texts += Self.descriptions(edit.model.editError)
        await edit.model.saveEdit()
        try #require(editAPI.updateCalls.count == 2)
        texts += Self.descriptions(edit.model.editError)

        // 찾지 못함·불러오기 실패의 상태
        let missing = ActionDetailHarness(
            actionsAPI: FakeActionsAPI(todo: [], details: [.failure(ActionDetailFixtures.notFound)]))
        await missing.model.onAppear()
        texts += Self.descriptions(missing.model.phase)
        let failed = ActionDetailHarness(
            actionsAPI: FakeActionsAPI(todo: [], details: [.failure(Fixtures.serverError)]))
        await failed.model.onAppear()
        texts += Self.descriptions(failed.model.phase)

        // 받은 오류 값
        texts += Self.descriptions(Fixtures.serverError)
        texts += Self.descriptions(Fixtures.offline)
        texts += Self.descriptions(ActionDetailFixtures.validation)

        #expect(!texts.isEmpty)
        #expect(Self.leaked([Self.content, Self.sourceText, Self.editedText], in: texts).isEmpty)
    }
}
