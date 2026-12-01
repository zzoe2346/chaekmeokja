import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 문장 상세 메뉴에서 "쪽수 고치기"를 빼고, 문장 고치기 시트에 쪽수 줄을 둔다(SEO-233).
@Suite
@MainActor
struct HighlightEditPageTests {
    private typealias Fixtures = HighlightDetailFixtures

    private static let text = "작은 습관이 큰 차이를 만든다"
    private static let conflict = APIError.server(status: 409, code: "CONFLICT", message: "사진을 아직 분석하고 있어요")

    private static func detail(text: String = text, page: Int? = 132, photoId: String? = "ph_1") -> HighlightDetail {
        Fixtures.detail(id: "hl_1", text: text, page: page, photoId: photoId)
    }

    @Test("SEO-233 V6 사진 있는 문장 → 메뉴 [문장 고치기, 문장 지우기] / 사진 없는 문장 → [문장 고치기, 문장 지우기]")
    func menuHasNoChangePage() async throws {
        let withPhoto = EditPageHarness(detail: Self.detail(photoId: "ph_1"))
        await withPhoto.model.onAppear()
        try #require(withPhoto.model.phase == .loaded)
        try #require(withPhoto.model.hasPhoto)
        #expect(withPhoto.model.menuItems == [.editText, .delete])

        let withoutPhoto = EditPageHarness(detail: Self.detail(photoId: nil))
        await withoutPhoto.model.onAppear()
        try #require(withoutPhoto.model.phase == .loaded)
        try #require(!withoutPhoto.model.hasPhoto)
        #expect(withoutPhoto.model.menuItems == [.editText, .delete])
    }

    @Test(
        "SEO-233 V6 사진 있는 문장 startEdit() → 쪽수 줄 보임, pageText \"132\", 안내 [\"비우면 쪽수 없이 저장해요\", \"같은 사진에서 나온 문장의 쪽수도 같이 바뀌어요\"] / 쪽수 없음 → \"\" / 사진 없는 문장 → 쪽수 줄 없음. 대조군: 둘 다 그대로 → 저장 꺼짐"
    )
    func editSheetShowsPageField() async throws {
        let harness = EditPageHarness(detail: Self.detail(page: 132))
        await harness.model.onAppear()

        harness.model.startEdit()

        let model = harness.model
        #expect(model.isEditSheetPresented)
        #expect(model.editText == Self.text)
        #expect(model.pageText == "132")
        #expect(model.showsPageField == true)
        #expect(model.pageHints == ["비우면 쪽수 없이 저장해요", "같은 사진에서 나온 문장의 쪽수도 같이 바뀌어요"])
        // 대조군: 글도 쪽수도 그대로 → 저장 꺼짐
        #expect(model.canSaveEdit == false)

        // 쪽수 없는 문장 → 빈 글
        let noPage = EditPageHarness(detail: Self.detail(page: nil))
        await noPage.model.onAppear()

        noPage.model.startEdit()

        #expect(noPage.model.pageText == "")
        #expect(noPage.model.showsPageField == true)
        #expect(noPage.model.canSaveEdit == false)

        // 사진 없는 문장 → 쪽수 줄 없음
        let noPhoto = EditPageHarness(detail: Self.detail(photoId: nil))
        await noPhoto.model.onAppear()

        noPhoto.model.startEdit()

        #expect(noPhoto.model.isEditSheetPresented)
        #expect(noPhoto.model.showsPageField == false)
    }

    @Test(
        "SEO-233 V6 글 그대로 쪽수만 \"200\" → 저장 켜짐, saveEdit() → PATCH /photos/ph_1 page 200 1번, 문장 고치기 0번, 시트 닫힘, 상세 쪽수 200 / \"\" → page null, 상세 쪽수 없음"
    )
    func savesPageOnly() async throws {
        let harness = EditPageHarness(
            detail: Self.detail(page: 132), photosAPI: EditPagePhotosAPI(results: [.success(200)]))
        await harness.model.onAppear()
        harness.model.startEdit()

        harness.model.pageText = "200"
        #expect(harness.model.canSaveEdit == true)

        await harness.model.saveEdit()

        #expect(harness.photosAPI.calls == [PageDeletePageCall(photoId: "ph_1", page: 200)])
        #expect(harness.editAPI.editCount == 0)
        #expect(!harness.model.isEditSheetPresented)
        #expect(harness.model.detail?.page == 200)
        #expect(harness.model.detail?.text == Self.text)
        #expect(harness.model.pageError == nil)

        // 비우고 저장 → page null
        let cleared = EditPageHarness(
            detail: Self.detail(page: 132), photosAPI: EditPagePhotosAPI(results: [.success(nil)]))
        await cleared.model.onAppear()
        cleared.model.startEdit()

        cleared.model.pageText = ""
        #expect(cleared.model.canSaveEdit == true)

        await cleared.model.saveEdit()

        #expect(cleared.photosAPI.calls == [PageDeletePageCall(photoId: "ph_1", page: nil)])
        #expect(cleared.editAPI.editCount == 0)
        #expect(!cleared.model.isEditSheetPresented)
        #expect(cleared.model.detail?.page == nil)
    }

    @Test(
        "SEO-233 V6 쪽수 \"0\"·\"10000\"·\"abc\" → 저장 꺼짐(글을 고쳤어도), saveEdit() → 요청 0번. 대조군: \"1\"·\"9999\" → 켜짐"
    )
    func rejectsPageOutOfRange() async throws {
        let harness = EditPageHarness(detail: Self.detail(page: 132))
        await harness.model.onAppear()
        harness.model.startEdit()
        let model = harness.model

        for page in ["0", "10000", "abc"] {
            model.editText = Self.text
            model.pageText = page
            #expect(model.canSaveEdit == false, "글 그대로, 쪽수 \(page)")

            model.editText = "새 글"
            #expect(model.canSaveEdit == false, "글 고침, 쪽수 \(page)")

            await model.saveEdit()
            #expect(model.isEditSheetPresented, "쪽수 \(page)")
        }
        #expect(harness.photosAPI.callCount == 0)
        #expect(harness.editAPI.editCount == 0)

        // 대조군: 경계 안
        model.editText = Self.text
        for page in ["1", "9999"] {
            model.pageText = page
            #expect(model.canSaveEdit == true, "쪽수 \(page)")
        }
    }

    @Test(
        "SEO-233 V6 글과 쪽수 둘 다 고침 → 문장 고치기 \"새 글\" 1번, PATCH /photos/ph_1 page 200 1번, 시트 닫힘, 상세 글 \"새 글\""
    )
    func savesTextAndPage() async throws {
        let harness = EditPageHarness(
            detail: Self.detail(page: 132),
            editAPI: EditFakeHighlightAPI(.success(Self.detail(text: "새 글", page: 132))),
            photosAPI: EditPagePhotosAPI(results: [.success(200)])
        )
        await harness.model.onAppear()
        harness.model.startEdit()

        harness.model.editText = "새 글"
        harness.model.pageText = "200"
        #expect(harness.model.canSaveEdit == true)

        await harness.model.saveEdit()

        #expect(harness.editAPI.calls == [EditCall(id: "hl_1", text: "새 글", method: .manual)])
        #expect(harness.photosAPI.calls == [PageDeletePageCall(photoId: "ph_1", page: 200)])
        #expect(!harness.model.isEditSheetPresented)
        #expect(harness.model.detail?.text == "새 글")
        #expect(harness.model.editError == nil)
        #expect(harness.model.pageError == nil)
    }

    @Test(
        "SEO-233 V6 글과 쪽수 고침, 쪽수만 409 → 시트 열린 채 pageError \"지금은 쪽수를 고칠 수 없어요\", 고친 글은 저장됨, 쪽수 132 그대로"
    )
    func pageConflictKeepsSheetButSavesText() async throws {
        let harness = EditPageHarness(
            detail: Self.detail(page: 132),
            editAPI: EditFakeHighlightAPI(.success(Self.detail(text: "새 글", page: 132))),
            photosAPI: EditPagePhotosAPI(results: [.failure(Self.conflict)])
        )
        await harness.model.onAppear()
        harness.model.startEdit()

        harness.model.editText = "새 글"
        harness.model.pageText = "200"
        await harness.model.saveEdit()

        #expect(harness.editAPI.calls == [EditCall(id: "hl_1", text: "새 글", method: .manual)])
        #expect(harness.photosAPI.calls == [PageDeletePageCall(photoId: "ph_1", page: 200)])
        #expect(harness.model.isEditSheetPresented)
        #expect(harness.model.pageError == "지금은 쪽수를 고칠 수 없어요")
        #expect(harness.model.detail?.text == "새 글")
        #expect(harness.model.detail?.page == 132)
    }

    @Test("SEO-233 (더함) 쪽수 그대로 글만 고침 → 문장 고치기 1번, PATCH /photos 0번, 시트 닫힘")
    func savesTextOnlyWithoutPagePatch() async throws {
        let harness = EditPageHarness(
            detail: Self.detail(page: 132),
            editAPI: EditFakeHighlightAPI(.success(Self.detail(text: "새 글", page: 132))),
            photosAPI: EditPagePhotosAPI(results: [.success(132)])
        )
        await harness.model.onAppear()
        harness.model.startEdit()

        harness.model.editText = "새 글"
        await harness.model.saveEdit()

        #expect(harness.editAPI.calls == [EditCall(id: "hl_1", text: "새 글", method: .manual)])
        #expect(harness.photosAPI.callCount == 0)
        #expect(!harness.model.isEditSheetPresented)
        #expect(harness.model.detail?.text == "새 글")
    }

    @Test(
        "SEO-233 (더함) 쪽수만 고쳐 응답 전 저장 두 번 → PATCH /photos 1번, 그동안 저장 꺼짐. 대조군: 응답 뒤 시트 닫힘, 쪽수 200",
        .timeLimit(.minutes(1))
    )
    func savesPageOnceWhileRequesting() async throws {
        let photosAPI = EditPagePhotosAPI(results: [.success(200)], holdFirst: true)
        let harness = EditPageHarness(detail: Self.detail(page: 132), photosAPI: photosAPI)
        await harness.model.onAppear()
        harness.model.startEdit()
        harness.model.pageText = "200"

        let first = Task { await harness.model.saveEdit() }
        await photosAPI.arrival()
        #expect(photosAPI.callCount == 1)
        #expect(harness.model.canSaveEdit == false)

        await harness.model.saveEdit()
        #expect(photosAPI.callCount == 1)

        photosAPI.release()
        await first.value

        #expect(photosAPI.calls == [PageDeletePageCall(photoId: "ph_1", page: 200)])
        #expect(!harness.model.isEditSheetPresented)
        #expect(harness.model.detail?.page == 200)
    }
}
