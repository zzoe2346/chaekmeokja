import DesignSystem
import Testing

/// `SentenceCard(.standalone)`의 따옴표를 켜고 끄는 `quoted`(SEO-233).
@MainActor
@Suite
struct SentenceCardQuotedTests {
    private static let text = "작은 습관이 큰 차이를 만든다"

    @Test(
        "SEO-233 V5 SentenceCard(.standalone, quoted: true).parts → quotedText가 “문장” / quoted: false → 문장 그대로. 대조군: quoted를 넘기지 않으면 따옴표 켬"
    )
    func quotedTurnsQuotesOnAndOff() {
        let quoted = SentenceCard(
            text: Self.text, source: "[책 제목] 132쪽", timeText: "3일 전", placement: .standalone,
            showAllTitle: nil, quoted: true)
        let plain = SentenceCard(
            text: Self.text, source: "[책 제목] 132쪽", timeText: "3일 전", placement: .standalone,
            showAllTitle: nil, quoted: false)
        let defaulted = SentenceCard(
            text: Self.text, source: "[책 제목] 132쪽", timeText: "3일 전", placement: .standalone,
            showAllTitle: nil)

        for isAccessibilitySize in [false, true] {
            #expect(
                quoted.parts(isAccessibilitySize: isAccessibilitySize).quotedText == "“작은 습관이 큰 차이를 만든다”",
                "접근성 크기 \(isAccessibilitySize)")
            #expect(
                plain.parts(isAccessibilitySize: isAccessibilitySize).quotedText == "작은 습관이 큰 차이를 만든다",
                "접근성 크기 \(isAccessibilitySize)")
            #expect(
                defaulted.parts(isAccessibilitySize: isAccessibilitySize).quotedText == "“작은 습관이 큰 차이를 만든다”",
                "접근성 크기 \(isAccessibilitySize)")
        }
        // 따옴표만 다르고 출처는 그대로다.
        #expect(plain.parts(isAccessibilitySize: false).source == "[책 제목] 132쪽")
    }
}
