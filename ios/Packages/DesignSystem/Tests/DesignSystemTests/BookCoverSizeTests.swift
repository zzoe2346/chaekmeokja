import DesignSystem
import SwiftUI
import Testing
import UIKit

/// 책 표지 크기 `BookCover.Size`. 책 줄 앞의 작은 표지(SEO-231 V3. 시안 값: 표지 S는 36×52pt, 글자 없음),
/// 독서 중 위 표지 `.m`(SEO-232 V1).
@MainActor
@Suite
struct BookCoverSizeTests {
    @Test(
        "SEO-231 V3 BookCover.Size.s → 36×52pt, showsTitle false, 그린 크기도 36×52. 대조군: .l → showsTitle true, BookCover(title:paletteIndex:)는 큰 표지라 36×52가 아님"
    )
    func smallCoverIsThirtySixByFiftyTwo() {
        #expect(BookCover.Size.s.width == 36)
        #expect(BookCover.Size.s.height == 52)
        #expect(BookCover.Size.s.showsTitle == false)

        let small = measure(BookCover(.s, title: "데미안", paletteIndex: 1))
        #expect(small.width == 36, "작은 표지 너비 \(small.width)")
        #expect(small.height == 52, "작은 표지 높이 \(small.height)")

        // 대조군: 큰 표지(기본값)
        #expect(BookCover.Size.l.showsTitle == true)
        let large = measure(BookCover(title: "데미안", paletteIndex: 1))
        let explicitLarge = measure(BookCover(.l, title: "데미안", paletteIndex: 1))
        #expect(large == explicitLarge)
        #expect(large.width > 36, "큰 표지 너비 \(large.width)")
        #expect(large.height > 52, "큰 표지 높이 \(large.height)")
    }

    @Test(
        "SEO-232 V1 BookCover.Size.m.frame 64×92, .l 92×132 / 그린 크기: size 없이 92×132, size: .m 64×92"
    )
    func sizes() {
        #expect(BookCover.Size.m.frame == CGSize(width: 64, height: 92))
        #expect(BookCover.Size.l.frame == CGSize(width: 92, height: 132))

        let large = measure(BookCover(title: "아주 작은 습관의 힘", paletteIndex: 2))
        let medium = measure(BookCover(.m, title: "아주 작은 습관의 힘", paletteIndex: 2))
        #expect(large == CGSize(width: 92, height: 132), "기본 \(large)")
        #expect(medium == CGSize(width: 64, height: 92), ".m \(medium)")
    }

    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
