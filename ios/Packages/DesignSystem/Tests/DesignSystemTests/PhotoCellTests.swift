import DesignSystem
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite
struct PhotoCellTests {
    @Test("IOS-06 V14 쪽 132, 순서 1은 \"132쪽\"과 \"1번째 사진\", 쪽 nil은 \"쪽 모름\"이고 썸네일이 없어도 셀 높이가 같다")
    func pageOrderAndHeight() {
        let known = PhotoCell(thumbnail: nil, page: 132, order: 1, hint: "탭하면 원본 보기").parts
        #expect(known.pageText == "132쪽")
        #expect(known.orderText == "1번째 사진")

        let unknown = PhotoCell(thumbnail: nil, page: nil, order: 1, hint: "탭하면 원본 보기").parts
        #expect(unknown.pageText == "쪽 모름")

        let withThumbnail = measure(
            PhotoCell(thumbnail: Image(systemName: "photo"), page: 132, order: 1, hint: "탭하면 원본 보기")
        )
        let withoutThumbnail = measure(
            PhotoCell(thumbnail: nil, page: 132, order: 1, hint: "탭하면 원본 보기")
        )
        #expect(
            withoutThumbnail.height == withThumbnail.height,
            "썸네일 없음 \(withoutThumbnail.height), 있음 \(withThumbnail.height)"
        )
    }

    @Test("IOS-06 V23 hint \"탭하면 원본 보기\"는 그 문구와 chevron.right가 있고 셀 아무 곳을 누르면 동작 1번이다")
    func hintChevronAndTap() {
        var taps = 0
        let parts = PhotoCell(
            thumbnail: Image(systemName: "photo"),
            page: 132,
            order: 1,
            hint: "탭하면 원본 보기",
            onTap: { taps += 1 }
        ).parts

        #expect(parts.hint == "탭하면 원본 보기")
        #expect(parts.chevronSymbol == "chevron.right")

        parts.tap.perform()
        #expect(taps == 1)
    }

    /// 너비 390pt를 제안해 크기를 잰다.
    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
