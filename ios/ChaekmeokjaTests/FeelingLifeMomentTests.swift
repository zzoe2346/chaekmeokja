import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 울림 장에서 기둥을 5단계(인생문장)에 놓을 때(SEO-277). 따로 카드를 띄우지 않고, 저장되면 묵직한 떨림만 울린다.
/// 금색은 `FeelingStepLiveEffectsTests`(SEO-284 V4)가 본다.
@MainActor
@Suite
struct FeelingLifeMomentTests {
    private typealias Fixtures = FeelingStepFixtures

    @Test(
        "SEO-277 V9 감상 없는 hl_2에서 기둥을 5에 놓음 → 인생문장 떨림 1번, 성공 떨림 0번, 같은 장에서 칩·한 줄 감상·다음 버튼이 바로 보임, 단계 인생문장. 대조군: 4에 놓으면 인생문장 떨림 0번, 성공 떨림 1번"
    )
    func fiveRumblesWithoutCard() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model

        #expect(model.lifeFeedbackCount == 0)

        await model.release(Fixtures.release(5))

        #expect(model.lifeFeedbackCount == 1)
        #expect(model.releaseFeedbackCount == 0)
        #expect(model.currentItem?.id == "hl_2")
        #expect(model.levelName == "인생문장")
        #expect(model.isLifeLevel)
        #expect(model.showsEmotions)
        #expect(model.showsMemo)
        #expect(model.showsNextButton)
        #expect(harness.server.feelingCalls == [FeelingCall(id: "hl_2", rating: 5, emotions: [], memo: "")])

        // 대조군: 4단계는 성공 떨림.
        let four = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])

        await four.model.release(Fixtures.release(4))

        #expect(four.model.lifeFeedbackCount == 0)
        #expect(four.model.releaseFeedbackCount == 1)
        #expect(four.model.isLifeLevel == false)
    }

    @Test(
        "SEO-277 V10 hl_2를 5에 놓고 PUT 응답 전 → 인생문장 떨림 0번, 응답 뒤 1번이고 PUT hl_2 rating 5 1번·서버 감상 5",
        .timeLimit(.minutes(1))
    )
    func rumblesAfterSave() async throws {
        let server = Fixtures.server()
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"], server: server)
        let model = harness.model
        server.hold(.feeling, call: 1)

        let releasing = Task { await model.release(Fixtures.release(5)) }
        await server.arrival(.feeling, calls: 1)

        #expect(model.lifeFeedbackCount == 0)

        server.release(.feeling, call: 1)
        await releasing.value

        #expect(model.lifeFeedbackCount == 1)
        #expect(server.feelingCalls == [FeelingCall(id: "hl_2", rating: 5, emotions: [], memo: "")])
        #expect(server.serverFeeling(id: "hl_2")?.rating == 5)
    }

    @Test(
        "SEO-277 V11 hl_2를 5에 놓았지만 PUT 실패(오프라인)로 서버에 감상 없음 → 인생문장 떨림 0번. 대조군: 같은 장에서 다시 5에 놓아 저장되면 1번"
    )
    func failedSaveDoesNotRumble() async throws {
        let server = Fixtures.server()
        server.failFeeling(call: 1, FeelingFixtures.offline)
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"], server: server)
        let model = harness.model

        await model.release(Fixtures.release(5))

        #expect(server.serverFeeling(id: "hl_2") == nil)
        #expect(model.lifeFeedbackCount == 0)

        // 대조군: 다시 놓아 저장되면 울린다.
        await model.release(Fixtures.release(5))

        #expect(server.serverFeeling(id: "hl_2")?.rating == 5)
        #expect(model.lifeFeedbackCount == 1)
    }

    @Test(
        "SEO-277 V12 두 문장 모두 5에 놓음 → 첫 장 떨림 1번, 다음, 둘째 장 떨림 2번, 서버 감상 hl_2·hl_3 모두 5"
    )
    func everyFiveRumbles() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model

        await model.release(Fixtures.release(5))
        #expect(model.lifeFeedbackCount == 1)
        model.next()

        #expect(model.currentItem?.id == "hl_3")
        #expect(model.lifeFeedbackCount == 1)

        await model.release(Fixtures.release(5))

        #expect(model.lifeFeedbackCount == 2)
        #expect(harness.server.serverFeeling(id: "hl_2")?.rating == 5)
        #expect(harness.server.serverFeeling(id: "hl_3")?.rating == 5)
    }

    @Test("SEO-277 V13 인생문장 떨림 → 차례 1은 묵직한 한 번, 2부터 딱딱한 떨림. 대조군: 차례 0은 떨림 없음(nil)")
    func lifeFeedbackShape() {
        #expect(FeelingStepView.lifeFeedback(tick: 0) == nil)
        #expect(FeelingStepView.lifeFeedback(tick: 1) == .impact(weight: .heavy, intensity: 1))
        #expect(FeelingStepView.lifeFeedback(tick: 2) == .impact(flexibility: .rigid, intensity: 0.9))
    }
}
