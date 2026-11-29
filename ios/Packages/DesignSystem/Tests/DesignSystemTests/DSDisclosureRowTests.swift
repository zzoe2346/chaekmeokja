import DesignSystem
import Foundation
import Testing

@MainActor
@Suite
struct DSDisclosureRowTests {
    @Test(
        "SEO-202 V9 DSDisclosureRow 펼침 → 꺾쇠 expanded(chevron.up), 읽는 값 expanded 문구. 접힘 → collapsed(chevron.down), collapsed 문구. 대조군: copy가 없으면 읽는 값 빈 글, DSChevron forward는 chevron.right"
    )
    func directionAndValue() {
        let copy = DSDisclosureRow.Copy(expanded: "펼쳐짐", collapsed: "접힘")

        let open = DSDisclosureRow("해본 것", count: "3", isExpanded: true, copy: copy) {}
        #expect(open.direction == .expanded)
        #expect(open.direction.symbol == "chevron.up")
        #expect(open.accessibilityValueText == "펼쳐짐")

        let closed = DSDisclosureRow("해본 것", isExpanded: false, copy: copy, accessibilityLabel: "해본 것 3개") {}
        #expect(closed.direction == .collapsed)
        #expect(closed.direction.symbol == "chevron.down")
        #expect(closed.accessibilityValueText == "접힘")

        let plain = DSDisclosureRow("해본 것", isExpanded: false) {}
        #expect(plain.accessibilityValueText == "")

        #expect(DSChevron.Direction.forward.symbol == "chevron.right")
    }
}
