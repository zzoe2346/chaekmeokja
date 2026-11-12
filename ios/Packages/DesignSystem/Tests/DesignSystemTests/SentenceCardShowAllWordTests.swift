import DesignSystem
import Testing

@MainActor
@Suite
struct SentenceCardShowAllWordTests {
    @Test("IOS-04 V10 91자 서재 카드의 버튼은 모두 보기, 90자 서재 카드와 단독 화면에서는 없다")
    func showAllWord() throws {
        let long = try sentence(length: 91)
        for isAccessibilitySize in [false, true] {
            let parts = card(long, placement: .library).parts(isAccessibilitySize: isAccessibilitySize)
            #expect(parts.showAll?.title == "모두 보기", "91자 서재 카드, 접근성 크기 \(isAccessibilitySize)")
        }

        // 대조군: 90자 서재 카드, 91자 단독 화면은 버튼이 없다.
        let short = try sentence(length: 90)
        #expect(card(short, placement: .library).parts(isAccessibilitySize: false).showAll == nil, "90자 서재 카드")
        #expect(card(long, placement: .standalone).parts(isAccessibilitySize: false).showAll == nil, "91자 단독 화면")
    }

    private func card(_ text: String, placement: SentenceCard.Placement) -> SentenceCard {
        SentenceCard(text: text, source: "지어낸 책 12쪽", timeText: "3일 전", placement: placement)
    }

    /// 지어낸 문장을 이어 붙여 공백 포함 `length`자로 자른다.
    private func sentence(length: Int) throws -> String {
        let base = "작은 습관이 쌓이면 하루의 모양이 조금씩 달라진다. "
        let text = String(String(repeating: base, count: length / base.count + 1).prefix(length))
        try #require(text.count == length)
        return text
    }
}
