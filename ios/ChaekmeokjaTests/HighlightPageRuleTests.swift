import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct HighlightPageRuleTests {
    private typealias Fixtures = HighlightDetailFixtures

    private static let text = "작은 습관이 큰 차이를 만든다"

    private func detail() -> HighlightDetail {
        Fixtures.detail(id: "hl_1", text: Self.text, page: 132, photoId: "ph_1")
    }

    @Test(
        "MY-05 V11 지금 쪽수 132: \"132\" → 저장 꺼짐 / \"200\"·\"\" → 켜짐 / \"abc\"·\"0\"·\"10000\" → 꺼짐 / \"abc\"로 savePage() → PATCH 0번, 오류 알림 없음 / \"132\" 그대로 savePage() → PATCH 0번. 대조군: \"200\" 저장 → PATCH 1번"
    )
    func pageSaveFollowsSameRule() async throws {
        let harness = PageDeleteHarness(
            detail: detail(),
            photosAPI: PageDeleteFakePhotosAPI(results: [.success(200)])
        )
        await harness.model.onAppear()
        harness.model.startPageEdit()
        try #require(harness.model.pageText == "132")

        #expect(harness.model.canSavePage == false)

        harness.model.pageText = "200"
        #expect(harness.model.canSavePage == true)

        harness.model.pageText = ""
        #expect(harness.model.canSavePage == true)

        harness.model.pageText = "abc"
        #expect(harness.model.canSavePage == false)

        harness.model.pageText = "0"
        #expect(harness.model.canSavePage == false)

        harness.model.pageText = "10000"
        #expect(harness.model.canSavePage == false)

        // "abc"로 저장 → 보내지 않고 알림도 없음
        harness.model.pageText = "abc"
        await harness.model.savePage()
        #expect(harness.photosAPI.callCount == 0)
        #expect(harness.model.isPageErrorPresented == false)

        // 지금 쪽수 그대로 저장 → 보내지 않음
        harness.model.pageText = "132"
        await harness.model.savePage()
        #expect(harness.photosAPI.callCount == 0)

        // 대조군: "200" 저장 → PATCH 1번
        harness.model.pageText = "200"
        await harness.model.savePage()
        #expect(harness.photosAPI.calls == [PageDeletePageCall(photoId: "ph_1", page: 200)])
    }

    @Test(
        "MY-05 V12 쪽수 저장 응답 전, 문장 고치기 저장 응답 전, 지우기 응답 전 → 각각 isMenuEnabled false. 대조군: 끝난 뒤 → true"
    )
    func menuIsDisabledWhileRequesting() async throws {
        // 쪽수 저장 응답 전
        let page = PageDeleteHarness(
            detail: detail(),
            photosAPI: PageDeleteFakePhotosAPI(results: [.success(200)], holdFirst: true)
        )
        await page.model.onAppear()
        page.model.startPageEdit()
        page.model.pageText = "200"

        let pageSave = Task { await page.model.savePage() }
        await page.waitForPageCalls(1)
        try #require(page.photosAPI.callCount == 1)
        #expect(page.model.isMenuEnabled == false)

        page.photosAPI.release()
        await pageSave.value
        #expect(page.model.isMenuEnabled == true)

        // 문장 고치기 저장 응답 전
        let editAPI = EditFakeHighlightAPI(
            holdFirst: true, .success(Fixtures.detail(id: "hl_1", text: "새 문장", page: 132, photoId: "ph_1")))
        let edit = EditHarness(detail: detail(), editAPI: editAPI)
        await edit.model.onAppear()
        edit.model.startEdit()
        edit.model.editText = "새 문장"

        let editSave = Task { await edit.model.saveEdit() }
        await edit.waitForEditCalls(1)
        try #require(edit.editAPI.editCount == 1)
        #expect(edit.model.isMenuEnabled == false)

        edit.editAPI.release()
        await editSave.value
        #expect(edit.model.isMenuEnabled == true)

        // 지우기 응답 전
        let delete = PageDeleteHarness(
            detail: detail(),
            editAPI: PageDeleteFakeEditAPI(results: [.failure(PageDeleteFixtures.serverError)], holdFirst: true)
        )
        await delete.model.onAppear()
        delete.model.startDelete()

        let deleting = Task { await delete.model.confirmDelete() }
        await delete.waitForDeleteCalls(1)
        try #require(delete.editAPI.deleteCount == 1)
        #expect(delete.model.isMenuEnabled == false)

        delete.editAPI.release()
        await deleting.value
        #expect(delete.model.isMenuEnabled == true)
    }
}
