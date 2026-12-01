import DesignSystem
import SwiftUI
import Testing

/// 독서 중 시계 글자 역할 `DSTextStyle.timer`(SEO-232 V1).
@MainActor
@Suite
struct DSTextStyleTimerTests {
    @Test("SEO-232 V1 DSTextStyle.timer → allCases에 있고, 글꼴이 다른 역할(number 포함) 모두와 다르다")
    func timerIsItsOwnRole() {
        #expect(DSTextStyle.allCases.contains(.timer))
        #expect(DSTextStyle.timer.font != DSTextStyle.number.font)
        for role in DSTextStyle.allCases where role != .timer {
            #expect(role.font != DSTextStyle.timer.font, "\(role) 글꼴이 timer와 같다")
        }
    }
}
