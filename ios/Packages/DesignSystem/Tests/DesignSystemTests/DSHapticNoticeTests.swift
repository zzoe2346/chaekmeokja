import SwiftUI
import Testing

@testable import DesignSystem

/// 알림 캡슐과 단계 넘김의 진동 값.
@Suite
struct DSHapticNoticeTests {
    @Test("알림 캡슐 진동 → 됐으면 성공, 안 됐으면 오류. 대조군: 둘은 다름")
    func noticeFeedbackFollowsTone() {
        #expect(DSHaptic.notice(.done) == .success)
        #expect(DSHaptic.notice(.failure) == .error)
        #expect(DSHaptic.notice(.done) != DSHaptic.notice(.failure))
    }

    @Test("단계 넘김 진동 → 중간 세기 한 번")
    func stepDoneIsMediumImpact() {
        #expect(DSHaptic.stepDone == .impact(weight: .medium))
    }
}
