import DesignSystem
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite
struct ProgressBannerTests {
    @Test("IOS-07 V15 done 2, total 3은 \"소화 중\"과 \"3장 중 2장\", 비율 2/3, 높이 0보다 크고 done 3·4, total 3은 높이 0이다")
    func progress() {
        let inProgress = ProgressBanner(done: 2, total: 3)
        #expect(inProgress.parts.title == "소화 중")
        #expect(inProgress.parts.countText == "3장 중 2장")
        #expect(abs(inProgress.parts.fraction - 2.0 / 3.0) < 0.0001, "비율 \(inProgress.parts.fraction)")
        let inProgressHeight = measure(inProgress).height
        #expect(inProgressHeight > 0, "높이 \(inProgressHeight)")

        let finished = measure(ProgressBanner(done: 3, total: 3)).height
        #expect(finished == 0, "done 3 높이 \(finished)")

        let over = ProgressBanner(done: 4, total: 3)
        let overHeight = measure(over).height
        #expect(overHeight == 0, "done 4 높이 \(overHeight)")
        #expect(over.parts.fraction <= 1, "done 4 비율 \(over.parts.fraction)")
    }

    @Test("IOS-07 V16 total 0은 높이 0이고 0으로 나누지 않는다")
    func zeroTotal() {
        let banner = ProgressBanner(done: 0, total: 0)
        let height = measure(banner).height
        #expect(height == 0, "높이 \(height)")
        #expect(banner.parts.fraction.isFinite, "비율 \(banner.parts.fraction)")
    }

    /// 너비 390pt를 제안해 크기를 잰다.
    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
