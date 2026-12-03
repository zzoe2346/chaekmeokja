import DesignSystem
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite
struct DSChipNoCheckTests {
    @Test("SEO-281 V1 DSChip 고른 칩 → 기호 nil. 대조군: 더하기 칩은 여전히 plus 기호")
    func selectedChipHasNoSymbol() {
        let on = DSChip("깨달음", kind: .choice(isOn: true)) {}.parts
        #expect(on.symbol == nil)

        let add = DSChip("직접 쓰기", kind: .add) {}.parts
        #expect(add.symbol == "plus")
    }

    @Test(
        "SEO-281 V2 DSChip 고른 칩 → brandTint 면과 brand 글자로 구분. 대조군: 안 고른 칩 → 면 없음, ink 글자, separator 테두리"
    )
    func selectedChipDiffersByColorOnly() {
        let on = DSChip("깨달음", kind: .choice(isOn: true)) {}.parts
        #expect(on.fill == .brandTint)
        #expect(on.foreground == .brand)
        #expect(on.stroke == nil)

        let off = DSChip("깨달음", kind: .choice(isOn: false)) {}.parts
        #expect(off.fill == nil)
        #expect(off.foreground == .ink)
        #expect(off.stroke == .separator)
        #expect(off.symbol == nil)
    }

    @Test("SEO-281 V3 같은 글자의 DSChip을 고르기 전후로 재면 → 너비가 같다. 대조군: 글자가 더 길면 너비가 더 넓다")
    func selectingKeepsWidth() {
        let on = measure(DSChip("깨달음", kind: .choice(isOn: true)) {})
        let off = measure(DSChip("깨달음", kind: .choice(isOn: false)) {})
        #expect(on.width == off.width, "고름 \(on.width), 안 고름 \(off.width)")

        let longer = measure(DSChip("깨달음과 위로", kind: .choice(isOn: false)) {})
        #expect(longer.width > off.width, "긴 글자 \(longer.width), 짧은 글자 \(off.width)")
    }

    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude))
    }
}
