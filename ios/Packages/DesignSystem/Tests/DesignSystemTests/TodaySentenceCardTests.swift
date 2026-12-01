import DesignSystem
import Testing

/// 서재 맨 위 오늘의 문장 카드 `TodaySentenceCard`(SEO-233).
@MainActor
@Suite
struct TodaySentenceCardTests {
    @Test(
        "SEO-233 V1 TodaySentenceCard.parts → 면 brandTintStrong(SEO-256), 모서리 24(xl), 안쪽 20(s5), 문장은 “문장”. 대조군: 모서리는 lg가 아님"
    )
    func parts() {
        let card = TodaySentenceCard(
            title: "오늘의 문장",
            text: "작은 습관이 큰 차이를 만든다",
            source: "[책 제목], 132쪽",
            accessibilityLabel: "오늘의 문장, 작은 습관이 큰 차이를 만든다",
            accessibilityHint: "오늘의 문장을 열어요",
            action: {}
        )

        for isAccessibilitySize in [false, true] {
            let parts = card.parts(isAccessibilitySize: isAccessibilitySize)
            #expect(parts.background == .brandTintStrong, "접근성 크기 \(isAccessibilitySize)")
            #expect(parts.cornerRadius == 24, "접근성 크기 \(isAccessibilitySize)")
            #expect(parts.cornerRadius == DSRadius.xl, "접근성 크기 \(isAccessibilitySize)")
            #expect(parts.padding == 20, "접근성 크기 \(isAccessibilitySize)")
            #expect(parts.padding == DSSpacing.s5, "접근성 크기 \(isAccessibilitySize)")
            #expect(parts.quotedText == "“작은 습관이 큰 차이를 만든다”", "접근성 크기 \(isAccessibilitySize)")
        }
        // 대조군: 지금 서재 카드가 쓰던 lg 모서리와 다르다.
        #expect(DSRadius.lg != DSRadius.xl)
    }
}
