import DesignSystem
import SwiftUI
import Testing
import UIKit

/// 숫자 칸 줄 `StatLine`(SEO-232 V5). 보통 글자 크기는 가로, 접근성 크기는 세로.
@MainActor
@Suite
struct StatLineTests {
    @Test(
        "SEO-232 V5 StatLine.isVertical → accessibility1·accessibility5 true, large·xxxLarge·xSmall false"
    )
    func verticalOnlyForAccessibilitySizes() {
        #expect(StatLine.isVertical(.accessibility1) == true)
        #expect(StatLine.isVertical(.accessibility5) == true)
        #expect(StatLine.isVertical(.large) == false)
        #expect(StatLine.isVertical(.xxxLarge) == false)
        #expect(StatLine.isVertical(.xSmall) == false)
    }

    @Test(
        "SEO-232 V5 세 칸 StatLine을 너비 390에 그림 → 글자 크기 large에서 높이 < 한 칸 높이 × 1.5(가로), accessibility2에서 높이 ≥ 한 칸 높이 × 2.5(세로)"
    )
    func drawsHorizontalOrVertical() {
        let items = [
            StatLine.Item(value: "58분", label: "읽은 시간"),
            StatLine.Item(value: "4장", label: "찍은 사진"),
            StatLine.Item(value: "3개", label: "남긴 문장"),
        ]
        #expect(items[0] == StatLine.Item(value: "58분", label: "읽은 시간"))
        #expect(items[0] != items[1])

        let largeLine = measure(StatLine(items), size: .large)
        let largeCell = measure(StatLine.Cell(items[0]), size: .large)
        #expect(largeLine.height < largeCell.height * 1.5, "줄 \(largeLine.height), 칸 \(largeCell.height)")

        let bigLine = measure(StatLine(items), size: .accessibility2)
        let bigCell = measure(StatLine.Cell(items[0]), size: .accessibility2)
        #expect(bigLine.height >= bigCell.height * 2.5, "줄 \(bigLine.height), 칸 \(bigCell.height)")
    }

    private func measure(_ view: some View, size: DynamicTypeSize) -> CGSize {
        UIHostingController(rootView: view.environment(\.dynamicTypeSize, size))
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
