import DesignSystem
import Foundation
import Testing

@MainActor
@Suite
struct SentenceRowTests {
    private let text = "질문은 오래 남는다"

    @Test(
        "SEO-202 V2 SentenceRow(text:source:timeText:).parts → 문장 그대로, 문장 스타일 sentenceMuted, 기본 3줄, 출처와 시각 그대로, 메타 색 inkTertiary. 대조군: lineLimit nil이면 nil, timeText를 안 주면 nil"
    )
    func parts() {
        let parts = SentenceRow(text: text, source: "지어낸 책 132쪽", timeText: "11월 8일").parts
        #expect(parts.text == text)
        #expect(parts.style == .sentenceMuted)
        #expect(parts.lineLimit == 3)
        #expect(parts.source == "지어낸 책 132쪽")
        #expect(parts.timeText == "11월 8일")
        #expect(parts.metaColor == .inkTertiary)

        let whole = SentenceRow(text: text, source: nil, lineLimit: nil).parts
        #expect(whole.lineLimit == nil)
        #expect(whole.source == nil)
        #expect(whole.timeText == nil)
    }
}
