import DesignSystem
import SwiftUI
import Testing
import UIKit

/// 제목 칸 안 "검색" 캡슐이 찾는 동안에도 같은 크기인지. 크기가 바뀌면 제목 칸 너비가 흔들린다.
@MainActor
@Suite
struct BusyTextSizeTests {
    @Test("DSBusyText가 돌기 시작함 → 캡슐 크기가 쉴 때와 같음. 대조군: 글자 대신 돌림표만 그리면 크기가 달라짐")
    func busyTextKeepsSize() {
        let idle = measure(
            Button {
            } label: {
                DSBusyText("검색", isBusy: false)
            }.dsCapsule())
        let busy = measure(
            Button {
            } label: {
                DSBusyText("검색", isBusy: true)
            }.dsCapsule())
        #expect(idle.width > 0)
        #expect(busy == idle)

        // 대조군: 같은 재기로, 글자를 돌림표로 바꿔 끼우면 너비가 달라진 것을 잡는다.
        let swapped = measure(
            Button {
            } label: {
                ProgressView().controlSize(.small)
            }.dsCapsule())
        #expect(swapped.width != idle.width)
    }

    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
