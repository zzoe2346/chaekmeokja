import DesignSystem
import Foundation

@testable import Chaekmeokja

/// SEO-172에서 지운 `ProgressBanner(done:total:)`를 머지된 앱 테스트(REV-01 V4)가 그대로 부르게 하는 준비.
/// 문구는 화면과 같은 카탈로그 키에서 받는다. 그래야 "띠 글자 == progressText" 판정이 뜻을 지킨다.
extension ProgressBanner {
    init(done: Int, total: Int) {
        self.init(
            done: done,
            total: total,
            title: String(localized: .reviewDigesting),
            countText: { total, shown in String(localized: .reviewDigestProgress(total, shown)) }
        )
    }
}
