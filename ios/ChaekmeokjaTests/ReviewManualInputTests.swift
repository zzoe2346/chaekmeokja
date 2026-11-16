import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReviewManualInputTests {
    @Test(
        "REV-10 V54 직접 입력 \"  [문장]  \" 저장 → 직접 입력 [\"[문장]\"], 버튼 \"1개 남기고 …\". 공백만 → 저장 꺼짐 / manualTextMaxLength 5에서 6자 → 꺼짐 / reviewManualTextsMax 2개 찬 뒤 → \"직접 입력하기\" 꺼짐"
    )
    func manualTextLimits() async throws {
        let harness = ReviewSelectHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo("ph_1", shotOrder: 1, status: .lowOcr),
                        ReviewFixtures.photo(
                            "ph_2", shotOrder: 2, status: .ready, marked: [ReviewFixtures.marked(3, 4)]),
                    ],
                    pollAfterMs: nil
                )),
            config: ReviewSelectFixtures.config(manualTextMaxLength: 5, reviewManualTextsMax: 2))
        let model = harness.model

        await model.onAppear()

        try #require(model.current?.photoId == "ph_1")
        try #require(model.selection(photoId: "ph_1")?.manualTexts == [])
        #expect(model.nextButtonText == "0개 남기고 다음 사진" || model.nextButtonText == "다음 사진")
        #expect(model.canAddManualText == true)

        // 앞뒤 공백을 지워 저장
        #expect(model.canSaveManualText("  [문장]  ") == true)
        model.addManualText("  [문장]  ")

        #expect(model.selection(photoId: "ph_1")?.manualTexts == ["[문장]"])
        #expect(model.selection(photoId: "ph_1")?.keepCount == 1)
        #expect(model.nextButtonText == "1개 남기고 다음 사진" || model.nextButtonText == "다음 사진")

        // 공백만 → 저장 꺼짐, 넣어도 무시
        #expect(model.canSaveManualText("   ") == false)
        #expect(model.canSaveManualText("") == false)
        model.addManualText("   ")
        #expect(model.selection(photoId: "ph_1")?.manualTexts == ["[문장]"])

        // manualTextMaxLength 5: 5자 → 켜짐(대조군), 6자 → 꺼짐
        #expect(model.canSaveManualText("가나다라마") == true)
        #expect(model.canSaveManualText("가나다라마바") == false)
        #expect(model.canSaveManualText("  가나다라마  ") == true)
        model.addManualText("가나다라마바")
        #expect(model.selection(photoId: "ph_1")?.manualTexts == ["[문장]"])

        // reviewManualTextsMax 2: 1개 → 켜짐, 2개 찬 뒤 → 꺼짐
        #expect(model.canAddManualText == true)
        model.addManualText("가나다라마")

        #expect(model.selection(photoId: "ph_1")?.manualTexts == ["[문장]", "가나다라마"])
        #expect(model.nextButtonText == "2개 남기고 다음 사진" || model.nextButtonText == "다음 사진")
        #expect(model.canAddManualText == false)

        // 대조군: 하나를 빼면 다시 켜짐
        model.removeManualText(at: 0)

        #expect(model.selection(photoId: "ph_1")?.manualTexts == ["가나다라마"])
        #expect(model.canAddManualText == true)

        // 대조군: 상한은 사진마다. 다른 사진은 비어 있어 켜짐
        model.addManualText("[문장]")
        try #require(model.canAddManualText == false)
        model.showNext()
        try #require(model.current?.photoId == "ph_2")

        #expect(model.canAddManualText == true)
        #expect(model.selection(photoId: "ph_2")?.manualTexts == [])
    }

    @Test("QA7-05 직접 쓴 문장 고치기: 0번을 \"  새 글  \"로 → [\"새 글\", \"둘\"], 개수 그대로. 대조군: 6자, 공백만, 없는 자리 → 그대로")
    func editManualText() async throws {
        let harness = ReviewSelectHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(3, 4)])],
                    pollAfterMs: nil)),
            config: ReviewSelectFixtures.config(manualTextMaxLength: 5, reviewManualTextsMax: 2))
        let model = harness.model
        await model.onAppear()
        model.addManualText("하나")
        model.addManualText("둘")
        try #require(model.canAddManualText == false)

        model.updateManualText(at: 0, "  새 글  ")
        #expect(model.selection(photoId: "ph_1")?.manualTexts == ["새 글", "둘"])
        #expect(model.nextButtonText == "3개 남기고 마치기" || model.nextButtonText == "마치기")

        model.updateManualText(at: 1, "가나다라마바")
        model.updateManualText(at: 1, "   ")
        model.updateManualText(at: 5, "셋")
        #expect(model.selection(photoId: "ph_1")?.manualTexts == ["새 글", "둘"])
    }
}
