import DesignSystem
import Testing

@MainActor
@Suite
struct ComponentGallerySampleTests {
    @Test("IOS-10 V20 컴포넌트 보기의 긴 문장 예시는 공백 포함 91자 이상이라 서재 카드에서 4줄과 전체 보기가 보인다")
    func longSample() {
        let text = ComponentGallery.Sample.long
        #expect(text.count >= 91, "긴 문장 예시 길이: \(text.count)자")
        #expect(SentenceLength.tier(text) == .long)

        let card = SentenceCard(text: text, source: "지어낸 책 12쪽", timeText: "3일 전", placement: .library)
        let parts = card.parts(isAccessibilitySize: false)
        #expect(parts.lineLimit == 4)
        #expect((["전체 보기", "모두 보기"] as [String?]).contains(parts.showAll?.title))
    }
}
