import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 울림 장(SEO-275)의 단계 이름·뜻과 감정 칩이 문장 상세 "내 감상" 칸과 같은 값인지.
@MainActor
@Suite
struct FeelingStepCopyTests {
    @Test(
        "SEO-275 V14 울림 장 단계 → 스쳐 감·머묾·스며듦·새겨짐·인생문장과 그 뜻(FeelingCopy.levels와 같음), 칩 → 위로 깨달음 공감 설렘 감탄 반성 의문 결심 8개(문장 상세 감상 칸과 같음). 5에 놓으면 인생문장·평생 가져갈 문장"
    )
    func levelsAndEmotionsMatchFeelingSection() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2"])
        let model = harness.model

        #expect(model.levels.map(\.name) == ["스쳐 감", "머묾", "스며듦", "새겨짐", "인생문장"])
        #expect(
            model.levels.map(\.meaning) == [
                "읽고 지나감", "잠깐 멈춰 다시 읽음", "생각이 조금 바뀜", "오래 기억하고 싶음", "평생 가져갈 문장",
            ])
        #expect(model.levels == FeelingCopy.levels)

        #expect(model.emotionChoices.count == 8)
        #expect(
            model.emotionChoices == [
                .comfort, .insight, .empathy, .excitement, .awe, .reflection, .question, .resolve,
            ])
        #expect(
            model.emotionChoices.map { FeelingCopy.emotionTitle($0) } == [
                "위로", "깨달음", "공감", "설렘", "감탄", "반성", "의문", "결심",
            ])

        // 문장 상세 "내 감상" 칸의 칩과 같다.
        let detail = HighlightFeelingHarness(server: FeelingStepFixtures.server(), id: "hl_2")
        #expect(model.emotionChoices == detail.model.feelingEditor.emotionChoices)

        await model.release(FeelingStepFixtures.release(5))

        #expect(model.levelName == "인생문장")
        #expect(model.levelMeaning == "평생 가져갈 문장")
    }
}
