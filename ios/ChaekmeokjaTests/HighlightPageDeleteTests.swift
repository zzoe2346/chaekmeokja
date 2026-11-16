import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct HighlightPageDeleteTests {
    private typealias Fixtures = HighlightDetailFixtures

    private static let text = "작은 습관이 큰 차이를 만든다"

    private func detail() -> HighlightDetail {
        Fixtures.detail(id: "hl_1", text: Self.text, page: 132, photoId: "ph_1")
    }

    // MARK: 쪽수 고치기

    @Test(
        "MY-05 V33 132 → 200으로 저장 → PATCH /photos/{photoId} 본문 pageNumber 200, 응답 200 → 상세 \"200쪽\", .edited 1번 / 비우고 저장 → 본문 pageNumber null, 상세 쪽수 없음"
    )
    func savesPageNumber() async throws {
        let harness = PageDeleteHarness(
            detail: detail(),
            photosAPI: PageDeleteFakePhotosAPI(results: [.success(200), .success(nil)])
        )
        await harness.model.onAppear()
        #expect(harness.model.dateLine == "132쪽, 10월 24일에 먹음" || harness.model.dateLine == "10월 24일")

        // 132 → 200
        harness.model.startPageEdit()
        #expect(harness.model.isPageAlertPresented)
        #expect(harness.model.pageText == "132")

        harness.model.pageText = "200"
        await harness.model.savePage()

        #expect(harness.photosAPI.calls == [PageDeletePageCall(photoId: "ph_1", page: 200)])
        #expect(harness.model.detail?.page == 200)
        #expect(harness.model.dateLine == "200쪽, 10월 24일에 먹음" || harness.model.dateLine == "10월 24일")
        #expect(harness.recorder.changes == [.edited(id: "hl_1", text: Self.text, page: 200)])

        // 비우고 저장 → null
        harness.model.startPageEdit()
        #expect(harness.model.pageText == "200")

        harness.model.pageText = ""
        await harness.model.savePage()

        #expect(
            harness.photosAPI.calls == [
                PageDeletePageCall(photoId: "ph_1", page: 200),
                PageDeletePageCall(photoId: "ph_1", page: nil),
            ])
        #expect(harness.model.detail?.page == nil)
        #expect(harness.model.dateLine == "10월 24일에 먹음" || harness.model.dateLine == "10월 24일")
        #expect(harness.recorder.changes.last == .edited(id: "hl_1", text: Self.text, page: nil))
    }

    @Test("MY-05 V64 쪽수 저장 응답 전 두 번 → PATCH /photos/{photoId} 1번. 대조군: 실패 뒤 다시 저장 → 합 2번")
    func savesPageOnceWhileRequesting() async throws {
        let harness = PageDeleteHarness(
            detail: detail(),
            photosAPI: PageDeleteFakePhotosAPI(
                results: [.failure(PageDeleteFixtures.offline), .success(200)],
                holdFirst: true
            )
        )
        await harness.model.onAppear()
        harness.model.startPageEdit()
        harness.model.pageText = "200"

        let first = Task { await harness.model.savePage() }
        await harness.waitForPageCalls(1)
        #expect(harness.photosAPI.callCount == 1)

        // 응답 전 다시 저장 → 합 1번
        await harness.model.savePage()
        #expect(harness.photosAPI.callCount == 1)

        harness.photosAPI.release()
        await first.value
        #expect(harness.photosAPI.callCount == 1)
        #expect(harness.recorder.changes.isEmpty)

        // 대조군: 실패 뒤 다시 저장 → 합 2번
        harness.model.pageText = "200"
        await harness.model.savePage()

        #expect(
            harness.photosAPI.calls == [
                PageDeletePageCall(photoId: "ph_1", page: 200),
                PageDeletePageCall(photoId: "ph_1", page: 200),
            ])
        #expect(harness.model.detail?.page == 200)
        #expect(harness.recorder.changes == [.edited(id: "hl_1", text: Self.text, page: 200)])
    }

    @Test("MY-05 V34 422 → 서버 message 알림, 상세 그대로 / 409 → \"지금은 쪽수를 고칠 수 없어요\"")
    func showsPageErrors() async throws {
        // 422 → 서버 message
        let invalid = PageDeleteHarness(
            detail: detail(),
            photosAPI: PageDeleteFakePhotosAPI(results: [.failure(PageDeleteFixtures.invalidPage)])
        )
        await invalid.model.onAppear()
        invalid.model.startPageEdit()
        invalid.model.pageText = "200"
        await invalid.model.savePage()

        #expect(invalid.photosAPI.callCount == 1)
        #expect(invalid.model.isPageErrorPresented)
        #expect(invalid.model.pageError == "쪽수는 1에서 9999 사이로 적어 주세요")
        #expect(invalid.model.detail == detail())
        #expect(invalid.model.dateLine == "132쪽, 10월 24일에 먹음" || invalid.model.dateLine == "10월 24일")
        #expect(invalid.recorder.changes.isEmpty)

        // 409 → 정해진 문구
        let conflict = PageDeleteHarness(
            detail: detail(),
            photosAPI: PageDeleteFakePhotosAPI(results: [.failure(PageDeleteFixtures.conflict)])
        )
        await conflict.model.onAppear()
        conflict.model.startPageEdit()
        conflict.model.pageText = "200"
        await conflict.model.savePage()

        #expect(conflict.photosAPI.callCount == 1)
        #expect(conflict.model.isPageErrorPresented)
        #expect(conflict.model.pageError == "지금은 쪽수를 고칠 수 없어요")
        #expect(conflict.model.detail == detail())
        #expect(conflict.recorder.changes.isEmpty)
    }

    // MARK: 지우기

    @Test(
        "MY-05 V35 \"문장 지우기\" → 확인 알림 문구가 시안과 같음. \"취소\" → DELETE 0번 / \"지우기\" → DELETE 1번, 204 → S13 닫힘, .deleted 1번"
    )
    func confirmsAndDeletes() async throws {
        let harness = PageDeleteHarness(
            detail: detail(),
            editAPI: PageDeleteFakeEditAPI(results: [.success(())])
        )
        await harness.model.onAppear()

        #expect(HighlightDetailModel.deleteConfirmTitle == "이 문장을 지울까요?")
        #expect(
            HighlightDetailModel.deleteConfirmMessage == "목록과 검색에서 빠져요. 이 문장에서 나온 해보기는 남고, 출처는 지운 문장으로 보여요")

        // "취소" → DELETE 0번
        harness.model.startDelete()
        #expect(harness.model.isDeleteConfirmPresented)

        harness.model.cancelDelete()
        #expect(!harness.model.isDeleteConfirmPresented)
        #expect(harness.editAPI.deleteCount == 0)
        #expect(harness.recorder.changes.isEmpty)
        #expect(harness.recorder.dismissCount == 0)

        // "지우기" → DELETE 1번, 204 → 닫힘
        harness.model.startDelete()
        #expect(harness.model.isDeleteConfirmPresented)

        await harness.model.confirmDelete()

        #expect(harness.editAPI.deleteIDs == ["hl_1"])
        #expect(harness.recorder.changes == [.deleted(id: "hl_1")])
        #expect(harness.recorder.dismissCount == 1)
    }

    @Test(
        "MY-05 V36 DELETE 404 → 204와 같이 닫힘, .deleted 1번 / 500 → \"지우지 못했어요\", 화면 그대로, .deleted 0번 / 응답 전 \"지우기\" 두 번 → DELETE 1번"
    )
    func handlesDeleteResults() async throws {
        // 404 → 204와 같음
        let gone = PageDeleteHarness(
            detail: detail(),
            editAPI: PageDeleteFakeEditAPI(results: [.failure(PageDeleteFixtures.notFound)])
        )
        await gone.model.onAppear()
        gone.model.startDelete()
        await gone.model.confirmDelete()

        #expect(gone.editAPI.deleteIDs == ["hl_1"])
        #expect(gone.recorder.changes == [.deleted(id: "hl_1")])
        #expect(gone.recorder.dismissCount == 1)

        // 500 → "지우지 못했어요", 화면 그대로
        let failed = PageDeleteHarness(
            detail: detail(),
            editAPI: PageDeleteFakeEditAPI(results: [.failure(PageDeleteFixtures.serverError)])
        )
        await failed.model.onAppear()
        failed.model.startDelete()
        await failed.model.confirmDelete()

        #expect(failed.editAPI.deleteCount == 1)
        #expect(failed.model.isDeleteErrorPresented)
        #expect(failed.model.deleteError == "지우지 못했어요. 다시 해 주세요")
        #expect(failed.model.phase == .loaded)
        #expect(failed.model.detail == detail())
        #expect(failed.recorder.changes.isEmpty)
        #expect(failed.recorder.dismissCount == 0)

        // 응답 전 "지우기" 두 번 → DELETE 1번
        let twice = PageDeleteHarness(
            detail: detail(),
            editAPI: PageDeleteFakeEditAPI(results: [.success(())], holdFirst: true)
        )
        await twice.model.onAppear()
        twice.model.startDelete()

        let first = Task { await twice.model.confirmDelete() }
        await twice.waitForDeleteCalls(1)
        #expect(twice.editAPI.deleteCount == 1)

        await twice.model.confirmDelete()
        #expect(twice.editAPI.deleteCount == 1)

        twice.editAPI.release()
        await first.value

        #expect(twice.editAPI.deleteIDs == ["hl_1"])
        #expect(twice.recorder.changes == [.deleted(id: "hl_1")])
        #expect(twice.recorder.dismissCount == 1)
    }
}
