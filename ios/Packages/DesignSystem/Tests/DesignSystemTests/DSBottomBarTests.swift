import DesignSystem
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite
struct DSBottomBarTests {
    @Test(
        "SEO-202 V1 DSBottomBar 여백 → spacing 8, topPadding 8, bottomPadding 8, horizontalPadding 16이고 높이 44 버튼 자리를 담으면 높이 60 이상. 대조군: 버튼 자리만 재면 44"
    )
    func spacingAndHeight() {
        #expect(DSBottomBar<EmptyView>.spacing == 8)
        #expect(DSBottomBar<EmptyView>.topPadding == 8)
        #expect(DSBottomBar<EmptyView>.bottomPadding == 8)
        #expect(DSBottomBar<EmptyView>.horizontalPadding == 16)

        let bar = measure(DSBottomBar { Color.clear.frame(width: 200, height: 44) })
        #expect(bar.height >= 60, "높이 \(bar.height)")

        // 대조군: 같은 재기로 담은 것만 재면 여백이 없다.
        let content = measure(Color.clear.frame(width: 200, height: 44))
        #expect(abs(content.height - 44) < 0.5, "높이 \(content.height)")

        // 안내 글이 들어가는 줄도 그린다.
        let note = measure(DSBottomBar { DSBottomBarNote("사진은 3장까지 고를 수 있어요") })
        #expect(note.height > 16, "높이 \(note.height)")
    }

    /// 너비 390pt를 제안해 크기를 잰다.
    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
