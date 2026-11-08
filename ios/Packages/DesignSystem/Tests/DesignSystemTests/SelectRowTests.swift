import DesignSystem
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite
struct SelectRowTests {
    private let first = "오늘 읽은 한 쪽이 내일의 생각을 바꾼다."
    private let second = "천천히 읽어도 끝까지 가면 된다."

    @Test("IOS-05 V10 선택된 한 문장 행의 접근성 문구는 문장과 \"선택됨\", 선택 안 된 행은 문장과 \"선택 안 됨\"이다")
    func accessibilityText() {
        let selected = SelectRow.accessibilityText(sentences: [first], isSelected: true)
        #expect(selected.contains(first), "선택됨 문구: \(selected)")
        #expect(selected.contains("선택됨"), "선택됨 문구: \(selected)")
        #expect(!selected.contains("선택 안 됨"), "선택됨 문구: \(selected)")

        let unselected = SelectRow.accessibilityText(sentences: [first], isSelected: false)
        #expect(unselected.contains(first), "선택 안 됨 문구: \(unselected)")
        #expect(unselected.contains("선택 안 됨"), "선택 안 됨 문구: \(unselected)")

        let selectedParts = row([first], isSelected: true).parts.accessibilityText
        #expect(selectedParts.contains(first), "선택된 행 문구: \(selectedParts)")
        #expect(selectedParts.contains("선택됨"), "선택된 행 문구: \(selectedParts)")
        #expect(!selectedParts.contains("선택 안 됨"), "선택된 행 문구: \(selectedParts)")

        let unselectedParts = row([first], isSelected: false).parts.accessibilityText
        #expect(unselectedParts.contains(first), "선택 안 된 행 문구: \(unselectedParts)")
        #expect(unselectedParts.contains("선택 안 됨"), "선택 안 된 행 문구: \(unselectedParts)")
    }

    @Test("IOS-05 V11 2문장 행은 \"2문장 묶음\"과 \"나누기\" 버튼, 사용자 지정 동작 \"나누기\"가 있고 1문장 행에는 셋 다 없다")
    func bundle() {
        let bundled = row([first, second], isSelected: true).parts
        #expect(bundled.bundleLabel == "2문장 묶음")
        #expect(bundled.splitButton?.title == "나누기")
        #expect(bundled.accessibilityActions.contains { $0.title == "나누기" })

        let single = row([first], isSelected: true).parts
        #expect(single.bundleLabel == nil)
        #expect(single.splitButton == nil)
        #expect(!single.accessibilityActions.contains { $0.title == "나누기" })
    }

    @Test("IOS-05 V12 \"나누기\" 버튼을 누르면 onSplit 1번, onToggle 0번이고 행의 다른 곳을 누르면 onToggle 1번이다")
    func taps() throws {
        var toggles = 0
        var splits = 0
        let parts = SelectRow(
            sentences: [first, second],
            isSelected: true,
            onToggle: { toggles += 1 },
            onSplit: { splits += 1 }
        ).parts

        let split = try #require(parts.splitButton)
        split.perform()
        #expect(splits == 1)
        #expect(toggles == 0)

        parts.rowTap.perform()
        #expect(toggles == 1)
    }

    @Test("IOS-05 V13 문장 한 줄 행의 높이는 44pt 이상이다")
    func minimumHeight() {
        let size = measure(row(["짧은 문장."], isSelected: false))
        #expect(size.height >= 44, "높이 \(size.height)")
    }

    private func row(_ sentences: [String], isSelected: Bool) -> SelectRow {
        SelectRow(sentences: sentences, isSelected: isSelected, onToggle: {})
    }

    /// 너비 390pt를 제안해 크기를 잰다.
    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
