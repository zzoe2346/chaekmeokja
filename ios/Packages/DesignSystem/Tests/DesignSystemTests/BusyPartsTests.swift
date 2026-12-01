import DesignSystem
import SwiftUI
import Testing
import UIKit

/// 처리 중 표시 부품(SEO-231): 주 버튼 라벨 `DSBusyLabel`(V9)과 목록 끝 돌림표 줄 `DSLoadingMoreRow`(V1).
@MainActor
@Suite
struct BusyPartsTests {
    @Test(
        "SEO-231 V9 DSBusyLabel(\"추가하고 독서 시작\", isBusy: true) → showsSpinner true. 대조군: isBusy false → showsSpinner false, 둘 다 그려짐"
    )
    func busyLabelShowsSpinnerBesideTitle() {
        let busy = DSBusyLabel("추가하고 독서 시작", isBusy: true)
        let idle = DSBusyLabel("추가하고 독서 시작", isBusy: false)

        #expect(busy.showsSpinner == true)
        #expect(idle.showsSpinner == false)

        #expect(measure(busy).width > 0)
        #expect(measure(idle).width > 0)
    }

    @Test(
        "SEO-231 V1·V9 컴포넌트 보기 → DSBusyLabel 묶음(file DSButton), DSLoadingMoreRow 묶음(file DSStateViews)이 칸 1개 이상, DSLoadingMoreRow()는 높이가 있음. 대조군: 없는 이름은 묶음 없음"
    )
    func gallerySectionsExist() throws {
        let sections = ComponentGallery.sections
        let busy = try #require(sections.first { $0.component == "DSBusyLabel" })
        #expect(busy.file == "DSButton")
        #expect(!busy.cells.isEmpty)
        let loadingMore = try #require(sections.first { $0.component == "DSLoadingMoreRow" })
        #expect(loadingMore.file == "DSStateViews")
        #expect(!loadingMore.cells.isEmpty)

        let row = measure(DSLoadingMoreRow())
        #expect(row.height > 0)

        // 대조군
        #expect(sections.first { $0.component == "DSNotABusyPart" } == nil)
    }

    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
