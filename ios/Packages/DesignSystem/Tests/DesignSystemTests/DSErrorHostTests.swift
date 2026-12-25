import DesignSystem
import SwiftUI
import Testing

@MainActor
@Suite
struct DSErrorHostTests {
    @Test("문구가 있으면 → 화면에 넘기는 오류 줄이 있고 warning 색. 대조군: 문구가 없으면 오류 줄도 없음")
    func passesErrorOnlyWithMessage() {
        #expect(DSErrorHost("저장하지 못했어요") { $0 }.error?.color == .warning)
        #expect(DSErrorHost(nil) { $0 }.error == nil)
    }
}
