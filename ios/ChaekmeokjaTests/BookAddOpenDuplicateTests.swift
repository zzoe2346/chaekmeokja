import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct BookAddOpenDuplicateTests {
    private func makeSheet(_ api: FakeThrowingBookAddAPI, recorder: OpenBookRecorder) -> BookAddModel {
        BookAddModel(
            bookAddAPI: api,
            titleMaxLength: 100,
            authorMaxLength: 100,
            onOpenBook: { id in recorder.record(id) }
        )
    }

    private func makeLibrary(_ api: FakeThrowingBookAddAPI, directory: URL) -> LibraryModel {
        LibraryModel(
            // 책이 하나도 없는 서재. 책이 있으면 "독서 시작"이 책 고르기 시트를 연다(2026-11-09-ios-reading-session SES-01).
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.empty(readingBookTotal: 0))),
            cache: LibraryCache(directory: directory),
            userID: LibraryFixtures.userA,
            bookAddAPI: api,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            store: DataStore()
        )
    }

    @Test(
        "LIB-03 V32 409 details.bookId \"bk_1\" → \"이미 서재에 있는 책이에요\"와 \"책 보기\", 누름 → onOpenBook(\"bk_1\"). 대조군: details 없는 409 → 같은 문구, \"책 보기\" 없음, 누름 → 0번"
    )
    func duplicateWithBookIdShowsOpenLink() async throws {
        let recorder = OpenBookRecorder()
        let sheet = makeSheet(FakeThrowingBookAddAPI(BookAddDuplicateFixtures.withBookId), recorder: recorder)
        sheet.title = "데미안"
        await sheet.add()

        #expect(sheet.message == "이미 서재에 있는 책이에요")
        #expect(sheet.duplicateBookId == "bk_1")
        #expect(sheet.showsOpenDuplicate)
        #expect(!sheet.canAdd)

        sheet.openDuplicate()
        #expect(recorder.openedIds == ["bk_1"])

        // 대조군: details에 bookId가 없는 409
        let plainRecorder = OpenBookRecorder()
        let plain = makeSheet(FakeThrowingBookAddAPI(BookAddDuplicateFixtures.withoutBookId), recorder: plainRecorder)
        plain.title = "데미안"
        await plain.add()

        #expect(plain.message == "이미 서재에 있는 책이에요")
        #expect(plain.duplicateBookId == nil)
        #expect(!plain.showsOpenDuplicate)
        plain.openDuplicate()
        #expect(plainRecorder.openedIds.isEmpty)
    }

    @Test(
        "LIB-03 V32 서재의 책 추가 시트에서 \"책 보기\" 누름 → 시트 닫힘, 서재 경로 끝이 .book(\"bk_1\"). 대조군: details 없는 409 → 시트 그대로, 경로 비어 있음"
    )
    func openDuplicateClosesSheetAndPushesBook() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let library = makeLibrary(FakeThrowingBookAddAPI(BookAddDuplicateFixtures.withBookId), directory: directory.url)
        await library.onAppear()
        library.startReading()
        let sheet = try #require(library.bookAdd)
        #expect(library.isBookAddPresented)
        #expect(library.path.isEmpty)

        sheet.title = "데미안"
        await sheet.add()
        #expect(sheet.showsOpenDuplicate)
        sheet.openDuplicate()

        #expect(!library.isBookAddPresented)
        #expect(library.path.last == AppRoute.book("bk_1"))
        #expect(library.path.count == 1)

        // 대조군: details에 bookId가 없는 409
        let otherDirectory = TestDirectory()
        defer { otherDirectory.tearDown() }
        let plainLibrary = makeLibrary(
            FakeThrowingBookAddAPI(BookAddDuplicateFixtures.withoutBookId), directory: otherDirectory.url)
        await plainLibrary.onAppear()
        plainLibrary.startReading()
        let plainSheet = try #require(plainLibrary.bookAdd)

        plainSheet.title = "데미안"
        await plainSheet.add()
        #expect(plainSheet.message == "이미 서재에 있는 책이에요")
        #expect(!plainSheet.showsOpenDuplicate)
        plainSheet.openDuplicate()

        #expect(plainLibrary.isBookAddPresented)
        #expect(plainLibrary.path.isEmpty)
    }
}
