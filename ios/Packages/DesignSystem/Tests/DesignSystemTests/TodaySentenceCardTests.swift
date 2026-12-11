import DesignSystem
import Testing

/// 홈 오늘의 문장 카드 `TodaySentenceCard`. 쇼츠 장과 같은 책 색 면, 따옴표 없는 문장.
@MainActor
@Suite
struct TodaySentenceCardTests {
    @Test(
        "SEO-233 V1 책을 넘긴 TodaySentenceCard.parts → 면 책 색(.book(paletteIndex: 2)), 모서리 16(lg, 옆 홈 카드와 같음), 안쪽 20(s5), 문장은 따옴표 없이. 대조군: 책이 없어도 흰 면(surface), 모서리 lg"
    )
    func parts() {
        let book = TodaySentenceCard.Book(title: "[책 제목]", paletteIndex: 2)
        let card = TodaySentenceCard(
            title: "오늘의 문장",
            text: "작은 습관이 큰 차이를 만든다",
            source: "[책 제목], 132쪽",
            dateText: "10월 24일",
            book: book,
            accessibilityLabel: "오늘의 문장, 작은 습관이 큰 차이를 만든다",
            accessibilityHint: "오늘의 문장을 열어요",
            action: {}
        )

        for isAccessibilitySize in [false, true] {
            let parts = card.parts(isAccessibilitySize: isAccessibilitySize)
            #expect(parts.background == .book(paletteIndex: 2), "접근성 크기 \(isAccessibilitySize)")
            #expect(parts.book == book, "접근성 크기 \(isAccessibilitySize)")
            #expect(parts.cornerRadius == 16, "접근성 크기 \(isAccessibilitySize)")
            #expect(parts.cornerRadius == DSRadius.lg, "접근성 크기 \(isAccessibilitySize)")
            #expect(parts.padding == 20, "접근성 크기 \(isAccessibilitySize)")
            #expect(parts.padding == DSSpacing.s5, "접근성 크기 \(isAccessibilitySize)")
            #expect(parts.text == "작은 습관이 큰 차이를 만든다", "접근성 크기 \(isAccessibilitySize)")
        }

        // 대조군: 책을 모르면 표지가 없고, 면과 모서리는 책을 알 때와 같다.
        let bookless = TodaySentenceCard(
            text: "작은 습관이 큰 차이를 만든다", source: "[책 제목], 132쪽",
            accessibilityLabel: "", accessibilityHint: "", action: {})
        #expect(bookless.parts(isAccessibilitySize: false).background == .token(.surface))
        #expect(bookless.parts(isAccessibilitySize: false).book == nil)
        #expect(bookless.parts(isAccessibilitySize: false).cornerRadius == DSRadius.lg)
    }
}
