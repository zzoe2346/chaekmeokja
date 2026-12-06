import Testing

@testable import DesignSystem

/// 책 표지 왼쪽 책등 띠. 색 표지에만 두고, 표지 사진을 덮었으면 그리지 않는다.
@Suite
struct BookCoverSpineTests {
    @Test("표지 사진을 덮은 큰 표지(.l, .xl) → 책등 띠 너비 0. 대조군: 같은 크기 색 표지 → .l 5, .xl 6")
    func pictureCoverHasNoSpine() {
        #expect(BookCover.Size.l.spineShade(showsPicture: true) == 0)
        #expect(BookCover.Size.xl.spineShade(showsPicture: true) == 0)

        // 대조군: 사진 없는 색 표지는 띠를 둔다
        #expect(BookCover.Size.l.spineShade(showsPicture: false) == 5)
        #expect(BookCover.Size.xl.spineShade(showsPicture: false) == 6)
    }

    @Test("작은 표지(.s, .m) → 사진이 있든 없든 책등 띠 너비 0")
    func smallCoverNeverHasSpine() {
        for size in [BookCover.Size.s, .m] {
            #expect(size.spineShade(showsPicture: true) == 0)
            #expect(size.spineShade(showsPicture: false) == 0)
        }
    }
}
