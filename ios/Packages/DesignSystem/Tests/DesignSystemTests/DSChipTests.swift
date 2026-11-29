import DesignSystem
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite
struct DSChipTests {
    @Test(
        "SEO-202 V4 DSChip 고른 칩 → brand 글자, brandTint 면, 테두리 없음, checkmark, 높이 44. 대조군: 안 고른 칩 → ink 글자, 면 없음, separator 테두리, 기호 없음, 같은 높이 44"
    )
    func choiceParts() {
        let on = DSChip("깨달음", kind: .choice(isOn: true)) {}.parts
        #expect(on.foreground == .brand)
        #expect(on.fill == .brandTint)
        #expect(on.stroke == nil)
        #expect(!on.isDashed)
        #expect(on.symbol == "checkmark")
        #expect(on.minHeight == 44)

        let off = DSChip("위로", kind: .choice(isOn: false)) {}.parts
        #expect(off.foreground == .ink)
        #expect(off.fill == nil)
        #expect(off.stroke == .separator)
        #expect(!off.isDashed)
        #expect(off.symbol == nil)
        #expect(off.minHeight == 44)
    }

    @Test(
        "SEO-202 V5 DSChip 더하기 칩 → inkSecondary 글자, controlOff 점선 테두리, plus 기호. 대조군: 고르는 칩은 점선이 아님"
    )
    func addParts() {
        let add = DSChip("직접 쓰기", kind: .add) {}.parts
        #expect(add.foreground == .inkSecondary)
        #expect(add.stroke == .controlOff)
        #expect(add.isDashed)
        #expect(add.symbol == "plus")

        #expect(!DSChip("위로", kind: .choice(isOn: false)) {}.parts.isDashed)
    }

    @Test(
        "SEO-202 V6 DSFlowLayout에 칩 6개를 너비 1000에 두면 한 줄(높이 88 미만), 너비 120에 두면 여러 줄로 넘어가 높이 132 이상"
    )
    func flowLayoutWraps() {
        let titles = ["위로", "깨달음", "질문", "용기", "다짐", "휴식"]
        let layout = DSFlowLayout()
        let chips = layout {
            ForEach(titles, id: \.self) { title in
                DSChip(title, kind: .choice(isOn: false)) {}
            }
        }

        let wide = measure(chips, width: 1000)
        #expect(wide.height >= 44, "넓을 때 높이 \(wide.height)")
        #expect(wide.height < 88, "넓을 때 높이 \(wide.height)")

        let narrow = measure(chips, width: 120)
        #expect(narrow.height >= 132, "좁을 때 높이 \(narrow.height)")
    }

    private func measure(_ view: some View, width: CGFloat) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
    }
}
