import DesignSystem
import Foundation
import SwiftUI
import Testing

@MainActor
@Suite
struct StatusChipChevronTests {
    @Test("메뉴를 준 BookTintHeader → 칩 ⌄ 표시, 글자 그대로. 대조군: 메뉴 없는 머리와 그냥 칩 → ⌄ 없음")
    func chevronOnlyWithMenu() {
        let withMenu = BookTintHeader(
            title: "책", author: nil, paletteIndex: 0, status: StatusChip("읽는 중")
        ) { Button("다 읽음") {} }
        #expect(withMenu.statusChip.parts.showsChevron)
        #expect(withMenu.statusChip.parts.text == "읽는 중")

        let plain = BookTintHeader(title: "책", author: nil, paletteIndex: 0, status: StatusChip("읽는 중"))
        #expect(!plain.statusChip.parts.showsChevron)
        #expect(!StatusChip("읽는 중").parts.showsChevron)
    }
}
