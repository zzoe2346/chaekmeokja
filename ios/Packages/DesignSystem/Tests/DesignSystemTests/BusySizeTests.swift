import DesignSystem
import SwiftUI
import Testing
import UIKit

/// 돌림표가 나타나도 버튼 라벨의 크기가 그대로인지. 크기가 바뀌면 가운데 맞춘 글자가 옆으로 밀린다.
@MainActor
@Suite
struct BusySizeTests {
    @Test("DSBusyLabel이 돌기 시작함 → 라벨 크기가 쉴 때와 같음. 대조군: 글자 옆에 돌림표를 더하는 HStack은 더 넓어짐")
    func busyLabelKeepsSize() {
        let idle = measure(DSBusyLabel("추가하고 독서 시작", isBusy: false))
        let busy = measure(DSBusyLabel("추가하고 독서 시작", isBusy: true))
        #expect(idle.width > 0)
        #expect(busy == idle)

        // 대조군: 같은 재기로, 돌림표가 자리를 차지하면 넓어진 것을 잡는다.
        let pushing = measure(
            HStack(spacing: DSSpacing.s2) {
                Text(verbatim: "추가하고 독서 시작")
                ProgressView().controlSize(.small)
            })
        #expect(pushing.width > idle.width)
    }

    @Test("DSBusyIcon이 돌기 시작함 → 아이콘 크기가 쉴 때와 같음(book.fill, magnifyingglass)")
    func busyIconKeepsSize() {
        for name in ["book.fill", "magnifyingglass"] {
            let idle = measure(DSBusyIcon(systemName: name, isBusy: false))
            let busy = measure(DSBusyIcon(systemName: name, isBusy: true))
            #expect(idle.width > 0)
            #expect(busy == idle, "\(name)")
        }
    }

    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
