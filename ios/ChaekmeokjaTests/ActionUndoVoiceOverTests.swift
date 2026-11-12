import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct ActionUndoVoiceOverTests {
    private typealias Fixtures = ActionListFixtures

    /// 해볼 것 act_1~3, counts {todo: 3, done: 0}. 다시 불러도 같은 첫 쪽.
    private static func threeTodo(deletes: [Result<Void, APIError>] = []) -> FakeActionsAPI {
        FakeActionsAPI(
            todo: [.success(Fixtures.page(Fixtures.todos(from: 1, count: 3), todo: 3, done: 0))],
            deletes: deletes
        )
    }

    @Test(
        "MY-09 V15 VoiceOver 켜짐, 밀어서 지우기 204 → 띠 \"해보기를 지웠어요\", 10초 넘겨도 띠 있음, canUndo true. 대조군: 꺼짐 → 4초 뒤 띠 없음 / 켜짐에서 DELETE 500 → 실패 띠가 2초 뒤 사라짐"
    )
    func voiceOverKeepsUndoBanner() async throws {
        let api = Self.threeTodo()
        let harness = ActionUndoVoiceOverHarness(actionsAPI: api, voiceOver: true)

        await harness.model.appear()
        await harness.model.delete(id: "act_2")

        #expect(api.deleteCalls == ["act_2"])
        #expect(harness.model.bannerText == "해보기를 지웠어요")
        // 띠를 숨기는 작업이 잠들 틈을 준다(켜짐이면 잠들지 않아 정한 횟수 뒤 끝난다).
        await harness.waitForSleeps(1)

        await harness.advance(by: .seconds(11))

        #expect(harness.model.bannerText != nil)
        #expect(harness.model.canUndo == true)

        // 대조군: VoiceOver 꺼짐 → 4초 뒤 띠 없음
        let offAPI = Self.threeTodo()
        let off = ActionUndoVoiceOverHarness(actionsAPI: offAPI, voiceOver: false)

        await off.model.appear()
        await off.model.delete(id: "act_2")
        try #require(off.model.bannerText == "해보기를 지웠어요")
        await off.waitForSleeps(1)

        await off.advance(by: .seconds(4)) { off.model.bannerText == nil }

        #expect(off.model.bannerText == nil)
        #expect(off.model.canUndo == false)

        // 켜짐에서 DELETE 500 → 실패 띠가 2초 뒤 사라짐
        let failAPI = Self.threeTodo(deletes: [.failure(Fixtures.serverError)])
        let fail = ActionUndoVoiceOverHarness(actionsAPI: failAPI, voiceOver: true)

        await fail.model.appear()
        await fail.model.delete(id: "act_2")
        try #require(fail.model.bannerText == "지우지 못했어요. 다시 해 주세요")
        await fail.waitForSleeps(1)

        await fail.advance(by: .seconds(2)) { fail.model.bannerText == nil }

        #expect(fail.model.bannerText == nil)
    }

    @Test(
        "MY-09 V15b VoiceOver 켜짐, 남은 띠에서 undo() → 지운 띠 아님, 되살리기 1번 / 또 지움 → 띠 \"해보기를 지웠어요\", 실행 취소 대상이 새 id / dismissBanner() → 띠 없음, canUndo false. 대조군: 꺼짐에서 undo() → 되살리기 1번"
    )
    func voiceOverBannerUndoReplaceAndDismiss() async throws {
        let api = Self.threeTodo()
        let harness = ActionUndoVoiceOverHarness(actionsAPI: api, voiceOver: true)

        await harness.model.appear()
        await harness.model.delete(id: "act_2")
        await harness.waitForSleeps(1)
        await harness.advance(by: .seconds(10))
        try #require(harness.model.bannerText == "해보기를 지웠어요")

        await harness.model.undo()

        #expect(harness.model.bannerText != "해보기를 지웠어요")
        #expect(api.restoreCalls == ["act_2"])

        // 다른 해보기를 또 지움 → 새 띠, 실행 취소 대상은 새 id
        try #require(harness.model.todoRows.map(\.id).contains("act_1"))
        await harness.model.delete(id: "act_1")

        #expect(harness.model.bannerText == "해보기를 지웠어요")
        #expect(harness.model.canUndo == true)

        await harness.model.undo()

        #expect(api.restoreCalls == ["act_2", "act_1"])

        // dismissBanner() → 띠와 실행 취소 대상을 지움
        try #require(harness.model.todoRows.map(\.id).contains("act_3"))
        await harness.model.delete(id: "act_3")
        try #require(harness.model.bannerText == "해보기를 지웠어요")

        harness.model.dismissBanner()

        #expect(harness.model.bannerText == nil)
        #expect(harness.model.canUndo == false)
        await harness.model.undo()
        #expect(api.restoreCalls == ["act_2", "act_1"])

        // 대조군: VoiceOver 꺼짐에서 같은 undo()
        let offAPI = Self.threeTodo()
        let off = ActionUndoVoiceOverHarness(actionsAPI: offAPI, voiceOver: false)

        await off.model.appear()
        await off.model.delete(id: "act_2")
        try #require(off.model.bannerText == "해보기를 지웠어요")

        await off.model.undo()

        #expect(offAPI.restoreCalls == ["act_2"])
    }
}
