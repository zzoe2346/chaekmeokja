import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct HighlightMenuTests {
    private typealias Fixtures = HighlightDetailFixtures

    @Test("MY-05 V8 사진 있는 문장 → 메뉴 [문장 고치기, 쪽수 고치기, 문장 지우기] / 사진 없음 → [문장 고치기, 문장 지우기]")
    func menuStartsWithEditText() async throws {
        let withPhoto = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .success(Fixtures.detail(photoId: "ph_1")))
        )
        await withPhoto.model.onAppear()
        #expect(withPhoto.model.phase == .loaded)
        #expect(withPhoto.model.menuItems == [.editText, .changePage, .delete])

        let withoutPhoto = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .success(Fixtures.detail(photoId: nil)))
        )
        await withoutPhoto.model.onAppear()
        #expect(withoutPhoto.model.phase == .loaded)
        #expect(withoutPhoto.model.menuItems == [.editText, .delete])
    }
}
