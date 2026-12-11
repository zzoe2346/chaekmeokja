import DesignSystem
import SwiftUI
import Testing
import UIKit

/// 꺼진 주요 버튼이 켜진 버튼과 같은 크기인지. 크기가 바뀌면 꺼지고 켜질 때 버튼과 둘레가 밀린다.
@MainActor
@Suite
struct PrimaryOffSizeTests {
    @Test("dsPrimary 버튼이 꺼짐 → 켜졌을 때와 같은 크기(가로 채움, 글자 폭). 대조군: 글자가 길면 글자 폭 버튼은 넓어짐")
    func offKeepsSize() {
        for fullWidth in [true, false] {
            let on = measure(button("추가하기", fullWidth: fullWidth, enabled: true))
            let off = measure(button("추가하기", fullWidth: fullWidth, enabled: false))
            #expect(on.width > 0)
            #expect(off == on, "fullWidth: \(fullWidth) on \(on) off \(off)")
        }

        // 대조군: 같은 재기로 폭이 달라지는 것을 잡는다.
        let short = measure(button("추가하기", fullWidth: false, enabled: true))
        let long = measure(button("추가하고 독서 시작하기", fullWidth: false, enabled: true))
        #expect(long.width > short.width)
    }

    private func button(_ title: String, fullWidth: Bool, enabled: Bool) -> some View {
        Button(title) {}
            .dsPrimary(fullWidth: fullWidth)
            .disabled(!enabled)
    }

    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
