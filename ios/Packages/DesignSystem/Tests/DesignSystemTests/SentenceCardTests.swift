import DesignSystem
import Testing

@MainActor
@Suite
struct SentenceCardTests {
    @Test("IOS-04 V7 문장 길이 40자, 41자, 90자, 91자는 quoteHero, sentence, sentence, body다")
    func styleByLength() throws {
        let cases: [(Int, SentenceStyle)] = [
            (40, .quoteHero), (41, .sentence), (90, .sentence), (91, .body),
        ]
        for (length, expected) in cases {
            let text = try sentence(length: length)
            #expect(SentenceLength.tier(text).style == expected, "\(length)자")
            #expect(
                card(text, placement: .library).parts(isAccessibilitySize: false).style == expected, "\(length)자 카드")
        }
    }

    @Test("IOS-04 V8 91자 서재 카드는 기본 4줄, 접근성 크기 6줄, 단독 화면은 제한 없고 40자 서재 카드도 제한 없다")
    func lineLimits() throws {
        let long = try sentence(length: 91)
        let library = card(long, placement: .library)
        let standalone = card(long, placement: .standalone)

        #expect(library.parts(isAccessibilitySize: false).lineLimit == 4)
        #expect(library.parts(isAccessibilitySize: true).lineLimit == 6)
        #expect(standalone.parts(isAccessibilitySize: false).lineLimit == nil)
        #expect(standalone.parts(isAccessibilitySize: true).lineLimit == nil)

        let short = try sentence(length: 40)
        #expect(card(short, placement: .library).parts(isAccessibilitySize: false).lineLimit == nil)
    }

    @Test("IOS-04 V9 서재 카드의 전체 보기는 91자 이상일 때만 있고 90자 이하와 단독 화면에서는 없다")
    func showAll() throws {
        let long = try sentence(length: 91)
        for isAccessibilitySize in [false, true] {
            let parts = card(long, placement: .library).parts(isAccessibilitySize: isAccessibilitySize)
            #expect(
                (["전체 보기", "모두 보기"] as [String?]).contains(parts.showAll?.title),
                "91자 서재 카드, 접근성 크기 \(isAccessibilitySize)")
        }

        for length in [40, 41, 90] {
            let text = try sentence(length: length)
            #expect(
                card(text, placement: .library).parts(isAccessibilitySize: false).showAll == nil, "\(length)자 서재 카드")
        }

        for isAccessibilitySize in [false, true] {
            let parts = card(long, placement: .standalone).parts(isAccessibilitySize: isAccessibilitySize)
            #expect(parts.showAll == nil, "91자 단독 화면, 접근성 크기 \(isAccessibilitySize)")
        }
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
