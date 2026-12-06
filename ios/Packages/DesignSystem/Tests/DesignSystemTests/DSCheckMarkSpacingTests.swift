import CoreGraphics
import DesignSystem
import Testing

/// 해보기 체크 원 둘레 규칙: 카드 끝 → 원 16pt, 원 → 글자 12pt, 누르는 칸 44pt 이상.
@MainActor
@Suite
struct DSCheckMarkSpacingTests {
    @Test("체크 원 옆 글자 → 원과 12pt 떨어짐. 대조군: 카드 안쪽 여백(카드 끝 → 원)은 16pt로 더 넓음")
    func textGapIsTwelve() {
        #expect(DSCheckMark.textGap == 12)
        #expect(DSWrapLayout.cardPadding == 16)
        #expect(DSWrapLayout.cardPadding > DSCheckMark.textGap)
    }

    @Test("보이는 원 22pt → 사방 11pt를 더해 누르는 칸 44pt. 대조군: 원이 44pt 이상이면 더하지 않음(0)")
    func tapOutsetKeepsFortyFour() {
        let outset = DSCheckMark.tapOutset(markSide: 22)
        #expect(outset == 11)
        #expect(22 + outset * 2 >= 44)

        let small = DSCheckMark.tapOutset(markSide: 17)
        #expect(17 + small * 2 >= 44)

        #expect(DSCheckMark.tapOutset(markSide: 44) == 0)
        #expect(DSCheckMark.tapOutset(markSide: 60) == 0)
    }
}
