import DesignSystem
import Foundation
import Testing

@MainActor
@Suite
struct SharedPartsTokenTests {
    @Test("SEO-202 V13 새 토큰 → DSRadius.xl == 24, DSSize.heroIcon == 72. 대조군: 있던 DSRadius.lg는 16 그대로")
    func newTokens() {
        #expect(DSRadius.xl == 24)
        #expect(DSSize.heroIcon == 72)
        #expect(DSRadius.lg == 16)
    }
}
