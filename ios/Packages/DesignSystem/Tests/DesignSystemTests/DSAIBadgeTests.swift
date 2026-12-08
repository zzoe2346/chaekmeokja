import Testing

@testable import DesignSystem

/// AI가 고른 것에 붙이는 꼬리표. 추천 문장 줄은 VoiceOver가 "AI 추천"으로 읽는다.
@MainActor
@Suite
struct DSAIBadgeTests {
    private let sentence = "정체성을 바꾸는 것이 가장 효과적인 변화다"

    @Test("AI-ASK V4 tag 추천 + tagIsAI인 한 문장 행 → 접근성 문구가 \"AI 추천, <문장>\". 대조군: tagIsAI 없음 → \"추천, <문장>\"")
    func markedTagReadsAIFirst() {
        let marked = SelectRow.accessibilityText(
            sentences: [sentence], isSelected: false,
            copy: SelectRow.Copy(
                selected: nil, unselected: nil, bundleLabel: nil, split: "나누기", tag: "추천", tagIsAI: true))
        #expect(marked == "AI 추천, \(sentence)")
        #expect(DSAIBadge.accessibilityText(label: "제안") == "AI 제안")

        // 대조군: 딱지가 없으면 꼬리표만 읽는다.
        let plain = SelectRow.accessibilityText(
            sentences: [sentence], isSelected: false,
            copy: SelectRow.Copy(selected: nil, unselected: nil, bundleLabel: nil, split: "나누기", tag: "추천"))
        #expect(plain == "추천, \(sentence)")
    }
}
