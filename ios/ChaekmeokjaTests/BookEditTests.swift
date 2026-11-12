import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct BookEditTests {
    private typealias Fixtures = BookDetailFixtures
    private typealias Edit = BookEditFixtures

    @Test(
        "LIB-05 V26 고치기 시트: 처음 값이 지금 제목·저자. 저자를 비우고 저장 → PATCH 본문 title, author null. 200 → 머리 제목이 바뀜 / 409 BOOK_DUPLICATE → \"이미 서재에 있는 책이에요\", 시트 그대로 / 제목 공백만 → 저장 꺼짐"
    )
    func editSheetClearsAuthorAndShowsDuplicate() async throws {
        let api = FakeBookEditAPI(updates: [
            .success(Fixtures.book(title: "새 제목", author: nil))
        ])
        let harness = BookEditHarness(
            book: Fixtures.book(title: "아주 작은 습관의 힘", author: "제임스 클리어"),
            bookEditAPI: api
        )
        await harness.model.onAppear()
        #expect(!harness.model.isEditSheetPresented)

        harness.model.startEditing()

        #expect(harness.model.isEditSheetPresented)
        #expect(harness.model.editTitle == "아주 작은 습관의 힘")
        #expect(harness.model.editAuthor == "제임스 클리어")
        // 시트를 연 직후의 저장 켜짐은 판정하지 않는다. 처음 값과 같으면 꺼지는 동작은 2026-11-13-ios-edit-flow V3가 본다.

        // 제목 공백만 → 저장 꺼짐
        harness.model.editTitle = "   "
        #expect(!harness.model.canSaveEdit)

        // 저자를 비우고 저장
        harness.model.editTitle = "새 제목"
        harness.model.editAuthor = ""
        #expect(harness.model.canSaveEdit)
        await harness.model.saveEdit()

        #expect(api.updateCalls == [BookUpdateCall(id: "bk_1", title: "새 제목", author: .clear, status: nil)])
        #expect(harness.model.title == "새 제목")
        #expect(harness.model.authorText == nil)
        #expect(!harness.model.isEditSheetPresented)
        #expect(harness.model.editTitleError == nil)

        // 저자 없는 책 → 처음 저자 값 ""
        let noAuthor = BookEditHarness(
            book: Fixtures.book(title: "데미안", author: nil),
            bookEditAPI: FakeBookEditAPI()
        )
        await noAuthor.model.onAppear()
        noAuthor.model.startEditing()
        #expect(noAuthor.model.editTitle == "데미안")
        #expect(noAuthor.model.editAuthor == "")

        // 409 BOOK_DUPLICATE
        let duplicateAPI = FakeBookEditAPI(updates: [.failure(Edit.duplicate)])
        let duplicate = BookEditHarness(
            book: Fixtures.book(title: "아주 작은 습관의 힘", author: "제임스 클리어"),
            bookEditAPI: duplicateAPI
        )
        await duplicate.model.onAppear()
        duplicate.model.startEditing()
        duplicate.model.editTitle = "데미안"
        await duplicate.model.saveEdit()

        #expect(duplicateAPI.updateCalls.count == 1)
        #expect(duplicate.model.editTitleError == "이미 서재에 있는 책이에요")
        #expect(duplicate.model.isEditSheetPresented)
        #expect(duplicate.model.editTitle == "데미안")
        #expect(duplicate.model.title == "아주 작은 습관의 힘")
        #expect(duplicate.recorder.bookChangedCount == 0)
    }

    @Test("LIB-05 V26b 저자 \"김 작가\"로 저장 → 본문 author \"김 작가\" / 422 → 서버 message, 시트 그대로")
    func editSheetSetsAuthorAndShowsValidation() async throws {
        let api = FakeBookEditAPI(updates: [
            .success(Fixtures.book(title: "아주 작은 습관의 힘", author: "김 작가"))
        ])
        let harness = BookEditHarness(
            book: Fixtures.book(title: "아주 작은 습관의 힘", author: nil),
            bookEditAPI: api
        )
        await harness.model.onAppear()
        harness.model.startEditing()
        harness.model.editAuthor = "김 작가"
        await harness.model.saveEdit()

        #expect(
            api.updateCalls == [
                BookUpdateCall(id: "bk_1", title: "아주 작은 습관의 힘", author: .set("김 작가"), status: nil)
            ])
        #expect(harness.model.authorText == "김 작가")
        #expect(!harness.model.isEditSheetPresented)

        // 422 → 서버 message
        let invalidAPI = FakeBookEditAPI(updates: [.failure(Edit.validation)])
        let invalid = BookEditHarness(
            book: Fixtures.book(title: "아주 작은 습관의 힘", author: nil),
            bookEditAPI: invalidAPI
        )
        await invalid.model.onAppear()
        invalid.model.startEditing()
        invalid.model.editTitle = "아주 긴 제목"
        invalid.model.editAuthor = "김 작가"
        await invalid.model.saveEdit()

        #expect(invalidAPI.updateCalls.count == 1)
        #expect(invalid.model.editError == "제목은 100자까지 쓸 수 있어요")
        #expect(invalid.model.isEditSheetPresented)
        #expect(invalid.model.editTitle == "아주 긴 제목")
        #expect(invalid.model.editAuthor == "김 작가")
        #expect(invalid.model.title == "아주 작은 습관의 힘")
        #expect(invalid.recorder.bookChangedCount == 0)
    }

    @Test(
        "LIB-06 V27 reading 책 메뉴 → \"다 읽음으로 표시\", 누름 → PATCH {status: \"finished\"}, 200 → 칩 \"다 읽음\", 메뉴는 \"다시 읽는 중으로\" / 그것을 누름 → {status: \"reading\"}"
    )
    func menuTogglesBookStatus() async throws {
        let api = FakeBookEditAPI(updates: [
            .success(Fixtures.book(status: .finished)),
            .success(Fixtures.book(status: .reading)),
        ])
        let harness = BookEditHarness(book: Fixtures.book(status: .reading), bookEditAPI: api)
        await harness.model.onAppear()

        #expect(harness.model.statusChipText == "읽는 중")
        #expect(harness.model.menuStatusTitle == "다 읽음으로 표시")

        await harness.model.toggleBookStatus()

        #expect(api.updateCalls == [BookUpdateCall(id: "bk_1", title: nil, author: .keep, status: .finished)])
        #expect(harness.model.statusChipText == "다 읽음")
        #expect(harness.model.menuStatusTitle == "다시 읽는 중으로")

        await harness.model.toggleBookStatus()

        #expect(api.updateCalls.count == 2)
        #expect(api.updateCalls.last == BookUpdateCall(id: "bk_1", title: nil, author: .keep, status: .reading))
        #expect(harness.model.statusChipText == "읽는 중")
        #expect(harness.model.menuStatusTitle == "다 읽음으로 표시")
    }

    @Test(
        "LIB-05 V28 지우기 → 확인 문구가 보임, 취소 → DELETE 0번 / 지우기 → DELETE 1번, 204 → 서재로 돌아감, 서재가 보일 때 GET /library 1번 더 / 409 BOOK_HAS_OPEN_SESSION → \"읽고 있는 세션이 있어요\", 책 상세 그대로 / 응답 전 지우기를 두 번 → DELETE 1번"
    )
    func deleteConfirmsDeletesAndReloadsLibrary() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let library = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())), directory: directory.url)
        await library.model.onAppear()
        #expect(library.libraryAPI.callCount == 1)

        let api = FakeBookEditAPI(deletes: [nil])
        let harness = BookEditHarness(
            bookEditAPI: api,
            onBookChanged: { library.model.bookDidChange() }
        )
        await harness.model.onAppear()

        // 확인 문구, 취소
        harness.model.startDelete()
        #expect(harness.model.isDeleteConfirmPresented)
        #expect(harness.model.deleteConfirmTitle == "이 책을 지울까요?")
        #expect(
            [
                "이 책에서 남긴 문장, 찍은 사진, 해보기가 모두 지워져요. 지운 뒤에는 되돌릴 수 없어요.",
                "이 책에서 남긴 문장, 찍은 사진, 해보기가 모두 지워져요. 지운 뒤에는 되돌릴 수 없어요",
            ].contains(harness.model.deleteConfirmMessage))

        harness.model.cancelDelete()
        await harness.settle()

        #expect(!harness.model.isDeleteConfirmPresented)
        #expect(api.deleteCalls.isEmpty)
        #expect(harness.recorder.deletedCount == 0)

        // 지우기 → 204
        harness.model.startDelete()
        await harness.model.confirmDelete()

        #expect(api.deleteCalls == ["bk_1"])
        #expect(harness.recorder.deletedCount == 1)
        #expect(harness.recorder.bookChangedCount == 1)
        #expect(harness.model.openSessionAlert == nil)

        // 서재가 다시 보임 → GET /library 1번 더
        await library.model.onAppear()
        await harness.settle()
        #expect(library.libraryAPI.callCount == 2)

        // 409 BOOK_HAS_OPEN_SESSION
        let openAPI = FakeBookEditAPI(deletes: [Edit.openSession])
        let open = BookEditHarness(book: Fixtures.book(title: "아주 작은 습관의 힘"), bookEditAPI: openAPI)
        await open.model.onAppear()
        open.model.startDelete()
        await open.model.confirmDelete()

        #expect(openAPI.deleteCalls == ["bk_1"])
        let alert = try #require(open.model.openSessionAlert)
        #expect(["읽고 있는 세션이 있어요", "지금 이 책으로 독서하고 있어요"].contains(alert.title))
        #expect(alert.message == "독서를 끝낸 뒤에 지울 수 있어요")
        #expect(open.recorder.deletedCount == 0)
        #expect(open.recorder.bookChangedCount == 0)
        #expect(open.model.phase == .loaded)
        #expect(open.model.title == "아주 작은 습관의 힘")

        // 응답 전 지우기를 두 번 → DELETE 1번
        let heldAPI = FakeBookEditAPI(deletes: [nil], holdDeletes: true)
        let held = BookEditHarness(bookEditAPI: heldAPI)
        await held.model.onAppear()
        held.model.startDelete()

        let first = Task { await held.model.confirmDelete() }
        await held.waitForDeleteCalls(1)
        let second = Task { await held.model.confirmDelete() }
        await held.waitForDeleteCalls(2)

        #expect(heldAPI.deleteCalls.count == 1)

        heldAPI.releaseDeletes()
        await first.value
        await second.value

        #expect(heldAPI.deleteCalls == ["bk_1"])
        #expect(held.recorder.deletedCount == 1)
    }

    @Test("LIB-05 V28b DELETE 404 → 서재로 돌아감, 알림 없음. 대조군: 409 BOOK_HAS_OPEN_SESSION → 책 상세에 남음")
    func deleteNotFoundReturnsToLibrary() async throws {
        let goneAPI = FakeBookEditAPI(deletes: [Edit.notFound])
        let gone = BookEditHarness(bookEditAPI: goneAPI)
        await gone.model.onAppear()
        gone.model.startDelete()
        await gone.model.confirmDelete()

        #expect(goneAPI.deleteCalls == ["bk_1"])
        #expect(gone.recorder.deletedCount == 1)
        #expect(gone.model.openSessionAlert == nil)

        // 대조군: 409
        let openAPI = FakeBookEditAPI(deletes: [Edit.openSession])
        let open = BookEditHarness(bookEditAPI: openAPI)
        await open.model.onAppear()
        open.model.startDelete()
        await open.model.confirmDelete()

        #expect(openAPI.deleteCalls == ["bk_1"])
        #expect(open.recorder.deletedCount == 0)
        #expect(open.model.openSessionAlert != nil)
    }

    @Test(
        "LIB-05 V29 이름 고치기·상태 바꾸기 뒤 서재로 돌아감 → GET /library 1번 더. 대조군: 책 상세를 열고 아무것도 바꾸지 않고 돌아감 → 더 부르지 않음"
    )
    func editAndStatusChangeReloadLibraryOnReturn() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }

        // 이름 고치기
        let edited = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())), directory: directory.url)
        await edited.model.onAppear()
        #expect(edited.libraryAPI.callCount == 1)

        let editHarness = BookEditHarness(
            book: Fixtures.book(title: "아주 작은 습관의 힘"),
            bookEditAPI: FakeBookEditAPI(updates: [.success(Fixtures.book(title: "새 제목"))]),
            onBookChanged: { edited.model.bookDidChange() }
        )
        await editHarness.model.onAppear()
        editHarness.model.startEditing()
        editHarness.model.editTitle = "새 제목"
        await editHarness.model.saveEdit()
        #expect(editHarness.recorder.bookChangedCount == 1)

        await edited.model.onAppear()
        await editHarness.settle()
        #expect(edited.libraryAPI.callCount == 2)

        // 상태 바꾸기
        let toggled = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())), directory: directory.url)
        await toggled.model.onAppear()
        #expect(toggled.libraryAPI.callCount == 1)

        let statusHarness = BookEditHarness(
            book: Fixtures.book(status: .reading),
            bookEditAPI: FakeBookEditAPI(updates: [.success(Fixtures.book(status: .finished))]),
            onBookChanged: { toggled.model.bookDidChange() }
        )
        await statusHarness.model.onAppear()
        await statusHarness.model.toggleBookStatus()
        #expect(statusHarness.recorder.bookChangedCount == 1)

        await toggled.model.onAppear()
        await statusHarness.settle()
        #expect(toggled.libraryAPI.callCount == 2)

        // 대조군: 아무것도 바꾸지 않고 돌아감
        let untouched = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())), directory: directory.url)
        await untouched.model.onAppear()

        let lookHarness = BookEditHarness(
            bookEditAPI: FakeBookEditAPI(),
            onBookChanged: { untouched.model.bookDidChange() }
        )
        await lookHarness.model.onAppear()
        #expect(lookHarness.recorder.bookChangedCount == 0)

        await untouched.model.onAppear()
        await lookHarness.settle()
        #expect(untouched.libraryAPI.callCount == 1)
    }
}
