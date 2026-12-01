import DesignSystem
import SwiftUI
import Testing
import UIKit

/// 책 표지 크기 `BookCover.Size`(SEO-232 V1). 독서 중 위 표지는 `.m`.
@MainActor
@Suite
struct BookCoverSizeTests {
    @Test(
        "SEO-232 V1 BookCover.Size.m.frame 64×92, .l 92×132 / 그린 크기: size 없이 92×132, size: .m 64×92"
    )
    func sizes() {
        #expect(BookCover.Size.m.frame == CGSize(width: 64, height: 92))
        #expect(BookCover.Size.l.frame == CGSize(width: 92, height: 132))

        let large = measure(BookCover(title: "아주 작은 습관의 힘", paletteIndex: 2))
        let medium = measure(BookCover(title: "아주 작은 습관의 힘", paletteIndex: 2, size: .m))
        #expect(large == CGSize(width: 92, height: 132), "기본 \(large)")
        #expect(medium == CGSize(width: 64, height: 92), ".m \(medium)")
    }

    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
