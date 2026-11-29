import DesignSystem
import Foundation
import Testing

@MainActor
@Suite
struct DSPromptSheetTests {
    @Test(
        "SEO-202 V8 DSPromptSheet 위 줄 → 닫기가 있거나 단계가 2개 이상이면 그림. 대조군: 닫기 없이 1단계이거나 둘 다 없으면 안 그림"
    )
    func topBar() {
        let withClose = DSPromptSheet(close: .init(label: "닫기") {}) {
        } bar: {
        }
        #expect(withClose.showsTopBar)

        let closeAndSingle = DSPromptSheet(close: .init(label: "닫기") {}, step: .init(current: 0, total: 1)) {
        } bar: {
        }
        #expect(closeAndSingle.showsTopBar)

        let steps = DSPromptSheet(step: .init(current: 0, total: 3)) {
        } bar: {
        }
        #expect(steps.showsTopBar)

        let single = DSPromptSheet(step: .init(current: 0, total: 1)) {
        } bar: {
        }
        #expect(!single.showsTopBar)

        let bare = DSPromptSheet {
        } bar: {
        }
        #expect(!bare.showsTopBar)
    }
}
