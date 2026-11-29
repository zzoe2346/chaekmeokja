import DesignSystem
import Foundation
import Testing

@MainActor
@Suite
struct DSInlineErrorTests {
    @Test(
        "SEO-202 V10 DSInlineError → 기호 exclamationmark.circle.fill, 색 warning(왼쪽 정렬과 가운데 정렬 모두)"
    )
    func symbolAndColor() {
        #expect(DSInlineError.symbol == "exclamationmark.circle.fill")
        #expect(DSInlineError("다시 시도해 주세요").color == .warning)
        #expect(DSInlineError("다시 시도해 주세요", alignment: .center).color == .warning)
    }
}
