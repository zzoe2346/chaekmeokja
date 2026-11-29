import DesignSystem
import Foundation
import Testing

@MainActor
@Suite
struct DSStepIndicatorTests {
    @Test(
        "SEO-202 V7 DSStepIndicator(current: 1, total: 3) → 점은 지남, 지금, 남음이고 읽는 글은 \"2 / 3\". accessibilityText를 주면 그 글. 대조군: current 0, total 1이면 점은 지금 하나, 글은 \"1 / 1\""
    )
    func dotsAndSpokenText() {
        let middle = DSStepIndicator(current: 1, total: 3)
        #expect(middle.dots == [.done, .current, .upcoming])
        #expect(middle.spokenText == "2 / 3")

        let custom = DSStepIndicator(current: 1, total: 3, accessibilityText: "세 질문 중 두 번째")
        #expect(custom.dots == [.done, .current, .upcoming])
        #expect(custom.spokenText == "세 질문 중 두 번째")

        let single = DSStepIndicator(current: 0, total: 1)
        #expect(single.dots == [.current])
        #expect(single.spokenText == "1 / 1")
    }
}
