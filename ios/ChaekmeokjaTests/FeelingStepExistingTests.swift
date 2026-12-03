import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 울림 장(SEO-275)의 문장에 이미 감상이 있을 때: 기둥과 칩이 저장된 값에서 시작하고, 덮어쓸 때 나머지 칸을 지킨다.
@MainActor
@Suite
struct FeelingStepExistingTests {
    private typealias Fixtures = FeelingStepFixtures

    /// hl_2에 울림 3·깨달음·감탄·한 줄 감상이 있고 hl_3은 감상이 없는 서버.
    private static func server() -> FeelingFakeHighlightServer {
        FeelingFakeHighlightServer(
            FeelingFixtures.detail(
                id: "hl_2", text: Fixtures.firstText,
                feeling: FeelingFixtures.feeling(rating: 3, emotions: [.insight, .awe], memo: "전에 쓴 글")),
            FeelingFixtures.detail(id: "hl_3", text: Fixtures.secondText)
        )
    }

    @Test(
        "SEO-275 V12 hl_2에 울림 3·[깨달음, 감탄]이 있으면 → 기둥 3에서 시작, 단계 스며듦, 칩 깨달음·감탄 켜짐(위로 꺼짐), 다음 버튼 \"다음 문장\"이 바로 보임, PUT 0번. 대조군: 감상 없는 hl_3은 기둥 없음·칩 꺼짐·버튼 없음"
    )
    func startsFromSavedFeeling() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"], server: Self.server())
        let model = harness.model

        #expect(model.currentItem?.id == "hl_2")
        #expect(model.pillarSelection == 3)
        #expect(model.levelName == "스며듦")
        #expect(model.levelMeaning == "생각이 조금 바뀜")
        #expect(model.hasReleased)
        #expect(model.showsNextButton)
        #expect(model.showsEmotions)
        #expect(model.nextButtonTitle == "다음 문장")
        #expect(model.isEmotionOn(.insight))
        #expect(model.isEmotionOn(.awe))
        #expect(model.isEmotionOn(.comfort) == false)
        #expect(model.editor?.value == FeelingEditor.Value(rating: 3, emotions: [.insight, .awe], memo: "전에 쓴 글"))
        #expect(harness.server.callCount(.feeling) == 0)

        model.next()

        #expect(model.currentItem?.id == "hl_3")
        #expect(model.pillarSelection == nil)
        #expect(model.hasReleased == false)
        #expect(model.showsNextButton == false)
        #expect(model.showsEmotions == false)
        #expect(model.isEmotionOn(.insight) == false)
        #expect(model.isEmotionOn(.awe) == false)
        #expect(harness.server.callCount(.feeling) == 0)
    }

    @Test(
        "SEO-275 V13 저장된 hl_2(3, [insight, awe], 글)에서 기둥을 5에 놓음 → PUT(5, [insight, awe], 전에 쓴 글), 깨달음을 끔 → PUT(5, [awe], 전에 쓴 글). 대조군: 감상 없는 hl_3을 2에 놓음 → PUT(2, [], \"\")"
    )
    func overwriteKeepsOtherFields() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"], server: Self.server())
        let model = harness.model

        await model.release(Fixtures.release(5, before: 3))
        await model.toggleEmotion(.insight)

        #expect(
            harness.server.feelingCalls == [
                FeelingCall(id: "hl_2", rating: 5, emotions: [.insight, .awe], memo: "전에 쓴 글"),
                FeelingCall(id: "hl_2", rating: 5, emotions: [.awe], memo: "전에 쓴 글"),
            ])
        #expect(harness.server.serverFeeling(id: "hl_2")?.memo == "전에 쓴 글")
        #expect(model.pillarSelection == 5)
        #expect(model.levelName == "인생문장")

        model.next()
        await model.release(Fixtures.release(2))

        #expect(
            Array(harness.server.feelingCalls.dropFirst(2)) == [
                FeelingCall(id: "hl_3", rating: 2, emotions: [], memo: "")
            ])
    }
}
