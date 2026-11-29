import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct BookPickerTests {
    @Test(
        "SES-01 V1 읽는 책 3권(첫 책 lastReadAt 있음), finishedBookCount 4 → \"마지막으로 읽은 책\" 1권, \"읽는 중\" 2권, \"다 읽은 책 4권\" 접힘, \"새 책 추가\". 대조군: 첫 책 lastReadAt null → \"마지막으로 읽은 책\" 칸 없음, \"읽는 중\" 3권"
    )
    func sectionsFromReadingBooks() async throws {
        let harness = BookPickerHarness(
            booksAPI: FakeBookListAPI(reading: [
                BookPage(
                    items: BookPickerFixtures.readingBooks(
                        count: 3, firstLastReadAt: BookPickerFixtures.lastReadAt),
                    nextCursor: nil
                )
            ]),
            finishedBookCount: 4
        )

        await harness.model.onAppear()

        #expect(harness.booksAPI.calls.map(\.status) == [.reading])
        let lastRead = try #require(harness.model.lastReadBook)
        #expect(lastRead.id == "bk_1")
        #expect(harness.model.readingBooks.map(\.id) == ["bk_2", "bk_3"])
        #expect(harness.model.finishedHeaderText == "다 읽은 책 4권")
        #expect(harness.model.isFinishedExpanded == false)
        #expect(harness.model.finishedBooks.isEmpty)
        #expect(harness.model.hasAddBookRow == true)

        // 대조군: 첫 책 lastReadAt null
        let control = BookPickerHarness(
            booksAPI: FakeBookListAPI(reading: [
                BookPage(items: BookPickerFixtures.readingBooks(count: 3, firstLastReadAt: nil), nextCursor: nil)
            ]),
            finishedBookCount: 4
        )

        await control.model.onAppear()

        #expect(control.model.lastReadBook == nil)
        #expect(control.model.readingBooks.map(\.id) == ["bk_1", "bk_2", "bk_3"])
        #expect(control.model.finishedHeaderText == "다 읽은 책 4권")
        #expect(control.model.hasAddBookRow == true)
    }

    @Test(
        "SES-01 V2 서재 readingBookTotal 0, finishedBookCount 0에서 독서 시작 → 책 고르기 없이 S04 시작 모드. 대조군: finishedBookCount 1 → 책 고르기 시트"
    )
    func emptyLibraryOpensBookAddInStartMode() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookPickerLibraryHarness(
            library: LibraryFixtures.empty(readingBookTotal: 0, finishedBookCount: 0),
            directory: directory.url
        )

        await harness.model.onAppear()
        harness.model.startReading()

        #expect(harness.model.isBookPickerPresented == false)
        #expect(harness.model.bookPicker == nil)
        #expect(harness.model.isBookAddPresented == true)
        let bookAdd = try #require(harness.model.bookAdd)
        #expect(bookAdd.mode == .addAndStart)

        // 대조군: 다 읽은 책 1권
        let controlDirectory = TestDirectory()
        defer { controlDirectory.tearDown() }
        let control = BookPickerLibraryHarness(
            library: LibraryFixtures.empty(readingBookTotal: 0, finishedBookCount: 1),
            directory: controlDirectory.url
        )

        await control.model.onAppear()
        control.model.startReading()

        #expect(control.model.isBookPickerPresented == true)
        #expect(control.model.bookPicker != nil)
        #expect(control.model.isBookAddPresented == false)
    }

    @Test(
        "SES-01 V3 책을 누름 → POST /sessions 본문 bookId가 그 책, 201 → 시트 닫힘, 시트가 다 닫힌 뒤(onDismiss) 세션 화면 .reading(새 ID). 대조군: 닫히기 전에는 세션 화면 없음"
    )
    func tappingBookStartsSession() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookPickerLibraryHarness(
            library: LibraryFixtures.full(),
            booksAPI: FakeBookListAPI(reading: [
                BookPage(
                    items: BookPickerFixtures.readingBooks(
                        count: 3, firstLastReadAt: BookPickerFixtures.lastReadAt),
                    nextCursor: nil
                )
            ]),
            sessionStartAPI: FakeSessionStartAPI(.started(sessionId: "se_new")),
            directory: directory.url
        )

        await harness.tapStartReading()
        #expect(harness.model.isBookPickerPresented == true)
        let picker = try #require(harness.model.bookPicker)

        await picker.start(bookId: "bk_2")

        #expect(harness.sessionStartAPI.bookIds == ["bk_2"])
        #expect(harness.model.isBookPickerPresented == false)
        #expect(harness.presented.routes.isEmpty)
        harness.model.bookPickerDidDismiss()
        #expect(harness.presented.routes == [.reading(sessionId: "se_new")])
    }

    @Test(
        "SES-01 V4 응답 전 다른 책을 또 누름 → POST /sessions 1번. 대조군: 첫 응답 연결 실패 뒤 다시 누름 → 합 2번"
    )
    func secondTapWhileStartingIsIgnored() async throws {
        let harness = BookPickerHarness(
            booksAPI: FakeBookListAPI(reading: [
                BookPage(items: BookPickerFixtures.readingBooks(count: 3, firstLastReadAt: nil), nextCursor: nil)
            ]),
            sessionStartAPI: FakeSessionStartAPI(holdFirst: true, .started(sessionId: "se_new")),
            finishedBookCount: 0
        )
        await harness.model.onAppear()

        let first = Task { await harness.model.start(bookId: "bk_1") }
        await BookPickerWaiting.until { harness.sessionStartAPI.callCount == 1 }
        #expect(harness.model.isStarting == true)

        await harness.model.start(bookId: "bk_2")

        #expect(harness.sessionStartAPI.callCount == 1)
        harness.sessionStartAPI.release()
        await first.value

        #expect(harness.sessionStartAPI.bookIds == ["bk_1"])
        #expect(harness.model.isStarting == false)
        #expect(harness.startedSessionIds.ids == ["se_new"])

        // 대조군: 첫 응답이 연결 실패 → 다시 누름
        let control = BookPickerHarness(
            booksAPI: FakeBookListAPI(reading: [
                BookPage(items: BookPickerFixtures.readingBooks(count: 3, firstLastReadAt: nil), nextCursor: nil)
            ]),
            sessionStartAPI: FakeSessionStartAPI(
                .failure(BookPickerFixtures.offline), .started(sessionId: "se_new")),
            finishedBookCount: 0
        )
        await control.model.onAppear()

        await control.model.start(bookId: "bk_1")
        #expect(control.model.isStarting == false)
        await control.model.start(bookId: "bk_1")

        #expect(control.sessionStartAPI.callCount == 2)
    }

    @Test(
        "SES-01 V5 409 SESSION_ALREADY_OPEN details.sessionId \"se_a\" → .reading(\"se_a\") / 404 → \"책을 찾지 못했어요\", GET /books 1번 더. 대조군: 500 → 시트 그대로, \"잠시 뒤에 다시 해 주세요\", GET /books 더 부르지 않음"
    )
    func startFailuresByResponse() async throws {
        let books = BookPickerFixtures.readingBooks(count: 3, firstLastReadAt: BookPickerFixtures.lastReadAt)

        // 409 SESSION_ALREADY_OPEN
        let openDirectory = TestDirectory()
        defer { openDirectory.tearDown() }
        let alreadyOpen = BookPickerLibraryHarness(
            library: LibraryFixtures.full(),
            booksAPI: FakeBookListAPI(reading: [BookPage(items: books, nextCursor: nil)]),
            sessionStartAPI: FakeSessionStartAPI(.failure(SessionStartError.alreadyOpen(sessionId: "se_a"))),
            directory: openDirectory.url
        )
        await alreadyOpen.tapStartReading()
        let openPicker = try #require(alreadyOpen.model.bookPicker)

        await openPicker.start(bookId: "bk_2")

        #expect(alreadyOpen.model.isBookPickerPresented == false)
        #expect(alreadyOpen.presented.routes.isEmpty)
        alreadyOpen.model.bookPickerDidDismiss()
        #expect(alreadyOpen.presented.routes == [.reading(sessionId: "se_a")])

        // 404
        let missingDirectory = TestDirectory()
        defer { missingDirectory.tearDown() }
        let missing = BookPickerLibraryHarness(
            library: LibraryFixtures.full(),
            booksAPI: FakeBookListAPI(reading: [
                BookPage(items: books, nextCursor: nil),
                BookPage(items: Array(books.dropLast()), nextCursor: nil),
            ]),
            sessionStartAPI: FakeSessionStartAPI(.failure(BookPickerFixtures.notFound)),
            directory: missingDirectory.url
        )
        await missing.tapStartReading()
        let missingPicker = try #require(missing.model.bookPicker)
        let callsBefore = missing.booksAPI.calls.count

        await missingPicker.start(bookId: "bk_3")
        await BookPickerWaiting.until { missing.booksAPI.calls.count > callsBefore }
        await BookPickerWaiting.settle()

        #expect(missingPicker.message == "책을 찾지 못했어요")
        #expect(missing.booksAPI.calls.count == callsBefore + 1)
        #expect(missing.presented.routes.isEmpty)

        // 대조군: 500
        let failDirectory = TestDirectory()
        defer { failDirectory.tearDown() }
        let failing = BookPickerLibraryHarness(
            library: LibraryFixtures.full(),
            booksAPI: FakeBookListAPI(reading: [
                BookPage(items: books, nextCursor: nil),
                BookPage(items: books, nextCursor: nil),
            ]),
            sessionStartAPI: FakeSessionStartAPI(.failure(BookPickerFixtures.serverError)),
            directory: failDirectory.url
        )
        await failing.tapStartReading()
        let failPicker = try #require(failing.model.bookPicker)
        let failCallsBefore = failing.booksAPI.calls.count

        await failPicker.start(bookId: "bk_2")
        await BookPickerWaiting.settle()

        #expect(failing.model.isBookPickerPresented == true)
        #expect(failPicker.message == "잠시 뒤에 다시 해 주세요")
        #expect(failing.booksAPI.calls.count == failCallsBefore)
        #expect(failing.presented.routes.isEmpty)
    }

    @Test(
        "SES-01 V6 다 읽은 책 펼침 → GET /books?status=finished&limit=20 1번, 끝에 닿고 nextCursor \"c1\" → cursor=c1 1번 더. 대조군: 펼치지 않음 → 0번"
    )
    func expandingFinishedBooksLoadsPages() async throws {
        let harness = BookPickerHarness(
            booksAPI: FakeBookListAPI(
                reading: [
                    BookPage(items: BookPickerFixtures.readingBooks(count: 2, firstLastReadAt: nil), nextCursor: nil)
                ],
                finished: [
                    BookPage(items: BookPickerFixtures.finishedBooks(from: 1, count: 20), nextCursor: "c1"),
                    BookPage(items: BookPickerFixtures.finishedBooks(from: 21, count: 3), nextCursor: nil),
                ]
            ),
            finishedBookCount: 23
        )

        await harness.model.onAppear()

        // 대조군: 펼치지 않음
        #expect(harness.booksAPI.calls.filter { $0.status == .finished }.isEmpty)
        #expect(harness.model.isFinishedExpanded == false)

        await harness.model.expandFinished()

        #expect(harness.model.isFinishedExpanded == true)
        let afterExpand = harness.booksAPI.calls.filter { $0.status == .finished }
        #expect(afterExpand == [BookListCall(status: .finished, cursor: nil, limit: 20)])
        #expect(harness.model.finishedBooks.count == 20)

        await harness.model.loadMoreFinished()

        let finishedCalls = harness.booksAPI.calls.filter { $0.status == .finished }
        #expect(finishedCalls.count == 2)
        #expect(finishedCalls.last?.cursor == "c1")
        #expect(harness.model.finishedBooks.count == 23)
    }

    @Test(
        "SES-01 V77 읽는 중 목록 끝에 닿고 nextCursor \"c2\" → GET /books?status=reading&cursor=c2 1번. 대조군: nextCursor null → 0번"
    )
    func readingListLoadsNextPage() async throws {
        let harness = BookPickerHarness(
            booksAPI: FakeBookListAPI(reading: [
                BookPage(
                    items: BookPickerFixtures.readingBooks(
                        from: 1, count: 20, firstLastReadAt: BookPickerFixtures.lastReadAt),
                    nextCursor: "c2"
                ),
                BookPage(
                    items: BookPickerFixtures.readingBooks(from: 21, count: 2, firstLastReadAt: nil),
                    nextCursor: nil
                ),
            ]),
            finishedBookCount: 0
        )

        await harness.model.onAppear()
        #expect(harness.booksAPI.calls.count == 1)

        await harness.model.loadMoreReading()

        let calls = harness.booksAPI.calls
        #expect(calls.count == 2)
        #expect(calls.last?.status == .reading)
        #expect(calls.last?.cursor == "c2")

        // 대조군: nextCursor null
        let control = BookPickerHarness(
            booksAPI: FakeBookListAPI(reading: [
                BookPage(items: BookPickerFixtures.readingBooks(count: 3, firstLastReadAt: nil), nextCursor: nil)
            ]),
            finishedBookCount: 0
        )

        await control.model.onAppear()
        let controlBefore = control.booksAPI.calls.count

        await control.model.loadMoreReading()

        #expect(control.booksAPI.calls.count == controlBefore)
        #expect(control.booksAPI.calls.filter { $0.cursor != nil }.isEmpty)
    }
}
