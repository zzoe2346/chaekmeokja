import DesignSystem
import SwiftUI
import Testing
import UIKit

/// 책 줄 앞의 작은 표지(SEO-231 V3). 시안 값: 표지 S는 36×52pt, 글자 없음.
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

    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
