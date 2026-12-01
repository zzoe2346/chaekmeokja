import DesignSystem
import Testing

/// 서재 오늘의 문장 카드 안에 "오늘의 문장" 글자가 없는지(SEO-252). 소제목은 카드 밖 `DSSectionHeader`가 그린다.
@MainActor
@Suite
struct TodaySentenceCardTitleTests {
    @Test(
        """
        SEO-252 V9 title 없이 만든 TodaySentenceCard → parts.title nil(카드 안 제목 글자 없음). \
        대조군: title "오늘의 문장"을 넘기면 parts.title "오늘의 문장"
        """
    )
    func cardWithoutTitle() {
        let card = TodaySentenceCard(
            text: "작은 습관이 큰 차이를 만든다",
            source: "[책 제목], 132쪽",
            accessibilityLabel: "오늘의 문장, 작은 습관이 큰 차이를 만든다",
            accessibilityHint: "오늘의 문장을 열어요",
            action: {}
        )
        for isAccessibilitySize in [false, true] {
            let parts = card.parts(isAccessibilitySize: isAccessibilitySize)
            #expect(parts.title == nil, "접근성 크기 \(isAccessibilitySize)")
            #expect(parts.quotedText == "“작은 습관이 큰 차이를 만든다”", "접근성 크기 \(isAccessibilitySize)")
        }

        // 대조군: 제목을 넘기면 그 값.
        let titled = TodaySentenceCard(
            title: "오늘의 문장",
            text: "작은 습관이 큰 차이를 만든다",
            source: "[책 제목], 132쪽",
            accessibilityLabel: "오늘의 문장, 작은 습관이 큰 차이를 만든다",
            accessibilityHint: "오늘의 문장을 열어요",
            action: {}
        )
        #expect(titled.parts(isAccessibilitySize: false).title == "오늘의 문장")
    }
}
