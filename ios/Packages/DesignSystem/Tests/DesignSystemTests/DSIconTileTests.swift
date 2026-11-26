import DesignSystem
import SwiftUI
import Testing
import UIKit

/// 브랜드색 아이콘 타일(SEO-172). 로그인 72pt, 업데이트·알림 권유 56pt 타일이 같은 컴포넌트다.
@MainActor
@Suite
struct DSIconTileTests {
    @Test("SEO-172 V16 DSIconTile size 56 → 56 x 56pt, size 72 → 72 x 72pt. 대조군: 안 그림이 작아도 타일 크기는 size 그대로")
    func tileSizeFollowsSize() {
        let small = measure(DSIconTile(size: 56) { Image(systemName: "bell") })
        #expect(small.width == 56, "56 타일 너비 \(small.width)")
        #expect(small.height == 56, "56 타일 높이 \(small.height)")

        let large = measure(DSIconTile(size: 72, background: DSColor.surface) { Image(systemName: "book") })
        #expect(large.width == 72, "72 타일 너비 \(large.width)")
        #expect(large.height == 72, "72 타일 높이 \(large.height)")

        // 대조군: 안 그림 크기와 상관없이 size를 따른다.
        let tiny = measure(DSIconTile(size: 56) { Color.clear.frame(width: 4, height: 4) })
        #expect(tiny.width == 56, "작은 안 그림 타일 너비 \(tiny.width)")
        #expect(tiny.height == 56, "작은 안 그림 타일 높이 \(tiny.height)")
    }

    /// 너비 390pt를 제안해 크기를 잰다.
    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
