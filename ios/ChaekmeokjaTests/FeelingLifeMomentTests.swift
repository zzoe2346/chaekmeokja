import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 울림 장에서 기둥을 5단계(인생문장)에 놓으면 나오는 인생문장 순간(SEO-277): 나오는 때, 햅틱, 저장 순서, "감정 고르기".
@MainActor
@Suite
struct FeelingLifeMomentTests {
    private typealias Fixtures = FeelingStepFixtures
    private typealias Item = FeelingStepModel.Item

    @Test(
        "SEO-277 V1 감상 없는 hl_2에서 기둥을 5에 놓음 → 인생문장 순간 hl_2(본문 그대로), 성공 햅틱 1번. 대조군: 4에 놓으면 순간 nil, 햅틱 0번, 칩 화면(칩·다음 버튼)이 바로 보임"
    )
    func fiveShowsLifeMoment() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model

        #expect(model.lifeMoment == nil)
        #expect(model.lifeMomentFeedbackCount == 0)

        await model.release(Fixtures.release(5))

        #expect(model.lifeMoment == Item(id: "hl_2", text: "작은 습관이 큰 차이를 만든다"))
        #expect(model.lifeMomentFeedbackCount == 1)

        // 대조군: 4단계는 순간 없이 칩 화면.
        let four = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])

        await four.model.release(Fixtures.release(4))

        #expect(four.model.lifeMoment == nil)
        #expect(four.model.lifeMomentFeedbackCount == 0)
        #expect(four.model.showsEmotions)
        #expect(four.model.showsNextButton)
        #expect(four.model.pillarSelection == 4)
        #expect(four.server.feelingCalls == [FeelingCall(id: "hl_2", rating: 4, emotions: [], memo: "")])
    }

    @Test(
        "SEO-277 V2 hl_2를 5에 놓고 PUT 응답 전 → 순간 nil, 응답 뒤 순간 hl_2가 나올 때 PUT hl_2 rating 5 1번·서버 감상 5. 앱을 다시 켜(새 DataStore) 같은 장을 열면 기둥 5",
        .timeLimit(.minutes(1))
    )
    func fiveIsSavedBeforeMoment() async throws {
        let server = Fixtures.server()
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"], server: server)
        let model = harness.model
        server.hold(.feeling, call: 1)

        let releasing = Task { await model.release(Fixtures.release(5)) }
        await server.arrival(.feeling, calls: 1)

        #expect(model.lifeMoment == nil)

        server.release(.feeling, call: 1)
        await releasing.value

        #expect(model.lifeMoment?.id == "hl_2")
        #expect(server.feelingCalls == [FeelingCall(id: "hl_2", rating: 5, emotions: [], memo: "")])
        #expect(server.serverFeeling(id: "hl_2")?.rating == 5)

        // 순간을 닫지 않고 앱을 다시 켬: 같은 서버, 새 DataStore.
        let reopened = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"], server: server)

        #expect(reopened.model.currentItem?.id == "hl_2")
        #expect(reopened.model.pillarSelection == 5)
        #expect(reopened.server.callCount(.feeling) == 1)
    }

    @Test(
        "SEO-277 V3 (더함) hl_2를 5에 놓았지만 PUT 실패(오프라인)로 서버에 감상 없음 → 순간 nil, 햅틱 0번. 대조군: 같은 장에서 다시 5에 놓아 저장되면 순간 hl_2, 햅틱 1번"
    )
    func failedSaveShowsNoMoment() async throws {
        let server = Fixtures.server()
        server.failFeeling(call: 1, FeelingFixtures.offline)
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"], server: server)
        let model = harness.model

        await model.release(Fixtures.release(5))

        #expect(server.serverFeeling(id: "hl_2") == nil)
        #expect(model.lifeMoment == nil)
        #expect(model.lifeMomentFeedbackCount == 0)

        // 대조군: 다시 놓아 저장되면 나온다.
        await model.release(Fixtures.release(5))

        #expect(server.serverFeeling(id: "hl_2")?.rating == 5)
        #expect(model.lifeMoment?.id == "hl_2")
        #expect(model.lifeMomentFeedbackCount == 1)
    }

    @Test(
        "SEO-277 V4 hl_2 인생문장 순간에서 \"감정 고르기\" → 순간 nil, 같은 장 hl_2(1 / 2), 기둥 5·단계 인생문장, 칩 화면. 칩 위로를 켜면 PUT(5, [comfort], \"\")"
    )
    func chooseEmotionReturnsToSameSentence() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model
        await model.release(Fixtures.release(5))
        #expect(model.lifeMoment?.id == "hl_2")

        model.closeLifeMoment()

        #expect(model.lifeMoment == nil)
        #expect(model.index == 0)
        #expect(model.currentItem?.id == "hl_2")
        #expect(model.progressText == "1 / 2")
        #expect(model.pillarSelection == 5)
        #expect(model.levelName == "인생문장")
        #expect(model.showsEmotions)
        #expect(model.showsNextButton)
        #expect(harness.routes.routes.isEmpty)

        await model.toggleEmotion(.comfort)

        #expect(
            harness.server.feelingCalls == [
                FeelingCall(id: "hl_2", rating: 5, emotions: [], memo: ""),
                FeelingCall(id: "hl_2", rating: 5, emotions: [.comfort], memo: ""),
            ])
        #expect(model.lifeMoment == nil)
        #expect(model.lifeMomentFeedbackCount == 1)
    }

    @Test(
        "SEO-277 V5 (더함) 두 문장 모두 5에 놓음(독서 한 번에 여러 인생문장) → 첫 장 순간 hl_2, 닫고 다음, 둘째 장 순간 hl_3, 햅틱 2번. 대조군: 다음 장으로 넘어가도 닫은 순간은 다시 나오지 않음(nil)"
    )
    func everyFiveShowsMoment() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model

        await model.release(Fixtures.release(5))
        #expect(model.lifeMoment?.id == "hl_2")
        model.closeLifeMoment()
        model.next()

        #expect(model.currentItem?.id == "hl_3")
        #expect(model.lifeMoment == nil)
        #expect(model.lifeMomentFeedbackCount == 1)

        await model.release(Fixtures.release(5))

        #expect(model.lifeMoment == Item(id: "hl_3", text: "새는 알에서 나오려고 투쟁한다"))
        #expect(model.lifeMomentFeedbackCount == 2)
        #expect(harness.server.serverFeeling(id: "hl_3")?.rating == 5)
    }
}
