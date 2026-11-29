import DesignSystem
import Foundation
import Testing

@MainActor
@Suite
struct SharedPartsGalleryTests {
    private static let newSections = [
        "DSBottomBar", "SentenceRow", "DSActionRow", "DSChip", "DSStepIndicator", "DSPromptSheet",
        "DSDisclosureRow", "DSInlineError", "DSTextStyle",
    ]

    @Test(
        "SEO-202 V16 컴포넌트 보기 → 새 묶음 9개(DSBottomBar…DSTextStyle)마다 칸 1개 이상, DSTextStyle은 역할마다 칸 하나, DSToast는 실행 취소 칸을 더해 3칸 이상. 대조군: StatusChip 묶음을 찾음"
    )
    func newSectionsHaveCells() throws {
        let sections = ComponentGallery.sections
        let names = sections.map(\.component)
        for name in Self.newSections {
            let section = sections.first { $0.component == name }
            #expect(section != nil, "\(name) 칸 묶음이 없다: \(names)")
            #expect(section?.cells.isEmpty == false, "\(name) 칸이 비었다")
        }

        let textStyle = try #require(sections.first { $0.component == "DSTextStyle" })
        #expect(textStyle.cells.count == DSTextStyle.allCases.count, "칸 \(textStyle.cells.map(\.title))")

        let toast = try #require(sections.first { $0.component == "DSToast" })
        #expect(toast.cells.count >= 3, "칸 \(toast.cells.map(\.title))")

        // 대조군: 같은 찾기로 이미 있는 묶음을 찾는다.
        #expect(sections.first { $0.component == "StatusChip" }?.cells.isEmpty == false)
    }
}
