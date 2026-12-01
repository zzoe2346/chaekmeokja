import DesignSystem
import Testing

/// 읽기 전용 감상 칸 `FeelingSummary`(SEO-233).
@MainActor
@Suite
struct FeelingSummaryTests {
    @Test(
        "SEO-233 V2 FeelingSummary에 감상 있음 → 머리 \"그때 남긴 감상\", 버튼 \"고치기\", 넘긴 감상 그대로 / 감상 nil → 머리 없음, 버튼 \"감상 남기기\", 감상 없음"
    )
    func partsFollowContent() {
        let content = FeelingSummary.Content(
            levelName: "새겨짐", levelMeaning: "오래 기억하고 싶음", emotions: ["위로", "결심"], memo: "회의 전에 다시 읽을 것")
        let filled = FeelingSummary(
            title: "그때 남긴 감상", editTitle: "고치기", emptyTitle: "감상 남기기", content: content, onEdit: {})
        let empty = FeelingSummary(
            title: "그때 남긴 감상", editTitle: "고치기", emptyTitle: "감상 남기기", content: nil, onEdit: {})

        #expect(filled.parts.header == "그때 남긴 감상")
        #expect(filled.parts.buttonTitle == "고치기")
        #expect(
            filled.parts.content
                == FeelingSummary.Content(
                    levelName: "새겨짐", levelMeaning: "오래 기억하고 싶음", emotions: ["위로", "결심"],
                    memo: "회의 전에 다시 읽을 것"))

        #expect(empty.parts.header == nil)
        #expect(empty.parts.buttonTitle == "감상 남기기")
        #expect(empty.parts.content == nil)
    }
}
