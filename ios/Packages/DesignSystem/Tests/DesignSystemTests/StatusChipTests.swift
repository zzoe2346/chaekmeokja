import DesignSystem
import Foundation
import Testing

@MainActor
@Suite
struct StatusChipTests {
    @Test(
        "IOS-24 V6 StatusChip(\"읽는 중\").parts → 글자 \"읽는 중\", 글자색 brand, 바탕 brandTint, 가로 여백 8, 세로 여백 4 / 컴포넌트 보기에 StatusChip 칸 1개 이상"
    )
    func partsAndGallery() throws {
        let parts = StatusChip("읽는 중").parts
        #expect(parts.text == "읽는 중")
        #expect(parts.foreground == .brand)
        #expect(parts.background == .brandTint)
        #expect(parts.horizontalPadding == 8)
        #expect(parts.verticalPadding == 4)

        let sections = ComponentGallery.sections
        let section = try #require(
            sections.first { $0.component == "StatusChip" }, "StatusChip 칸 묶음이 없다: \(sections.map(\.component))")
        #expect(!section.cells.isEmpty, "StatusChip 칸이 비었다")
    }
}
