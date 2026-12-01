import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 목록 끝 이어 받기의 작은 돌림표 줄(SEO-231 V1). 화면은 이 값으로 끝 줄 자리에 `DSLoadingMoreRow`를 그린다.
/// 다음 쪽 요청을 가짜의 문에 세워 두고, 그동안과 그 뒤의 화면 모델 값을 본다.
@Suite
@MainActor
struct LoadingMoreRowTests {
    @Test(
        "SEO-231 V1 문장 탭 끝 줄이 보여 cursor=c1 다음 쪽을 받는 동안 → isLoadingMore true, 받은 뒤 false, 줄 25개. 대조군: 첫 쪽 받는 중 false / nextCursor null이면 끝 줄이 보여도 false",
        .timeLimit(.minutes(1))
    )
    func mySentencesLoadingMore() async throws {
        let firstPage = MySentencesFixtures.highlights(from: 1, count: 20)
        let secondPage = MySentencesFixtures.highlights(from: 21, count: 5)
        let api = KeyedHighlightListAPI(fallback: .success(MySentencesFixtures.page(firstPage, nextCursor: "c1")))
        api.respond(cursor: "c1", with: .success(MySentencesFixtures.page(secondPage, nextCursor: nil)))
        api.hold()
        api.hold(cursor: "c1")
        let harness = MySentencesFilterHarness(highlightsAPI: api)

        // 대조군: 첫 쪽을 받는 중
        let appearing = Task { await harness.model.onAppear() }
        await api.arrival()
        #expect(harness.model.isLoadingMore == false)
        api.release()
        await appearing.value
        let lastID = try #require(harness.model.rows.last?.id)
        #expect(lastID == "hl_20")
        #expect(harness.model.isLoadingMore == false)

        let loading = Task { await harness.model.rowDidAppear(id: lastID) }
        await api.arrival(cursor: "c1")

        #expect(harness.model.isLoadingMore == true)

        api.release(cursor: "c1")
        await loading.value

        #expect(harness.model.isLoadingMore == false)
        #expect(harness.model.rows.count == 25)

        // 대조군: 다음 쪽이 없음
        let control = MySentencesFilterHarness(
            highlightsAPI: KeyedHighlightListAPI(
                fallback: .success(MySentencesFixtures.page(firstPage, nextCursor: nil))))
        await control.model.onAppear()
        let controlLastID = try #require(control.model.rows.last?.id)
        await control.model.rowDidAppear(id: controlLastID)

        #expect(control.model.isLoadingMore == false)
        #expect(control.highlightsAPI.callCount == 1)
    }

    @Test(
        "SEO-231 V1 책 고르기 읽는 중 목록 끝, cursor=c2 다음 쪽을 받는 동안 → isLoadingMoreReading true, isLoadingMoreFinished false, 받은 뒤 false. 대조군: 첫 쪽 받는 중 false / nextCursor null → false",
        .timeLimit(.minutes(1))
    )
    func bookPickerReadingLoadingMore() async throws {
        let firstGate = UploadGate()
        let nextGate = UploadGate()
        let api = GatedBookListAPI(
            base: FakeBookListAPI(reading: [
                BookPage(
                    items: BookPickerFixtures.readingBooks(
                        from: 1, count: 20, firstLastReadAt: BookPickerFixtures.lastReadAt),
                    nextCursor: "c2"),
                BookPage(
                    items: BookPickerFixtures.readingBooks(from: 21, count: 2, firstLastReadAt: nil), nextCursor: nil),
            ]),
            status: .reading, firstPage: firstGate, nextPage: nextGate
        )
        let model = Self.picker(api)

        // 대조군: 첫 쪽을 받는 중
        let appearing = Task { await model.onAppear() }
        await firstGate.arrival()
        #expect(model.isLoadingMoreReading == false)
        firstGate.open()
        await appearing.value
        #expect(model.isLoadingMoreReading == false)

        let loading = Task { await model.loadMoreReading() }
        await nextGate.arrival()

        #expect(model.isLoadingMoreReading == true)
        #expect(model.isLoadingMoreFinished == false)

        nextGate.open()
        await loading.value

        #expect(model.isLoadingMoreReading == false)
        #expect(api.base.calls.last == BookListCall(status: .reading, cursor: "c2", limit: 20))
        #expect(model.readingBooks.map(\.id).contains("bk_22"))

        // 대조군: 다음 쪽이 없음
        let control = Self.picker(
            FakeBookListAPI(reading: [
                BookPage(items: BookPickerFixtures.readingBooks(count: 3, firstLastReadAt: nil), nextCursor: nil)
            ]))
        await control.onAppear()
        await control.loadMoreReading()

        #expect(control.isLoadingMoreReading == false)
    }

    @Test(
        "SEO-231 V1 책 고르기 다 읽은 책 펼침 뒤 끝, cursor=c1 다음 쪽을 받는 동안 → isLoadingMoreFinished true, isLoadingMoreReading false, 받은 뒤 false. 대조군: 펼쳐 첫 쪽 받는 중 → false",
        .timeLimit(.minutes(1))
    )
    func bookPickerFinishedLoadingMore() async throws {
        let firstGate = UploadGate()
        let nextGate = UploadGate()
        let api = GatedBookListAPI(
            base: FakeBookListAPI(
                reading: [
                    BookPage(items: BookPickerFixtures.readingBooks(count: 2, firstLastReadAt: nil), nextCursor: nil)
                ],
                finished: [
                    BookPage(items: BookPickerFixtures.finishedBooks(from: 1, count: 20), nextCursor: "c1"),
                    BookPage(items: BookPickerFixtures.finishedBooks(from: 21, count: 3), nextCursor: nil),
                ]
            ),
            status: .finished, firstPage: firstGate, nextPage: nextGate
        )
        let model = Self.picker(api, finishedBookCount: 23)
        await model.onAppear()

        // 대조군: 펼쳐 첫 쪽을 받는 중
        let expanding = Task { await model.expandFinished() }
        await firstGate.arrival()
        #expect(model.isLoadingMoreFinished == false)
        firstGate.open()
        await expanding.value
        try #require(model.finishedBooks.count == 20)

        let loading = Task { await model.loadMoreFinished() }
        await nextGate.arrival()

        #expect(model.isLoadingMoreFinished == true)
        #expect(model.isLoadingMoreReading == false)

        nextGate.open()
        await loading.value

        #expect(model.isLoadingMoreFinished == false)
        #expect(model.finishedBooks.count == 23)
    }

    @Test(
        "SEO-231 V1 서재 다 읽은 책 펼침 뒤 끝, cursor=c1 다음 쪽을 받는 동안 → isLoadingMoreFinished true, 받은 뒤 false, 25권. 대조군: expandFinishedBooks() 첫 쪽 받는 중 → false",
        .timeLimit(.minutes(1))
    )
    func libraryFinishedLoadingMore() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let firstGate = UploadGate()
        let nextGate = UploadGate()
        let api = GatedBookListAPI(
            base: FakeBookListAPI(finished: [
                BookPage(items: BookListFixtures.books(from: 101, count: 20), nextCursor: "c1"),
                BookPage(items: BookListFixtures.books(from: 121, count: 5), nextCursor: nil),
            ]),
            status: .finished, firstPage: firstGate, nextPage: nextGate
        )
        let model = LibraryModel(
            libraryAPI: FakeLibraryAPI(
                .success(
                    BookListFixtures.library(
                        readingBooks: BookListFixtures.books(from: 1, count: 1), readingBookTotal: 1,
                        finishedBookCount: 25))),
            cache: LibraryCache(directory: directory.url),
            userID: LibraryFixtures.userA,
            store: DataStore(booksAPI: api)
        )
        await model.onAppear()
        #expect(model.isLoadingMoreFinished == false)

        // 대조군: 펼쳐 첫 쪽을 받는 중
        let expanding = Task { await model.expandFinishedBooks() }
        await firstGate.arrival()
        #expect(model.isLoadingMoreFinished == false)
        firstGate.open()
        await expanding.value
        try #require(model.finishedBooks.count == 20)

        let loading = Task { await model.loadMoreFinishedBooks() }
        await nextGate.arrival()

        #expect(model.isLoadingMoreFinished == true)

        nextGate.open()
        await loading.value

        #expect(model.isLoadingMoreFinished == false)
        #expect(model.finishedBooks.count == 25)
    }

    @Test(
        "SEO-231 V1 책별 해보기 목록(bookId bk_1) 끝 줄이 보여 cursor=c1을 받는 동안 → isLoadingMore true, 받은 뒤 false, 25줄. 대조군: 첫 쪽 받는 중 false / nextCursor null → false",
        .timeLimit(.minutes(1))
    )
    func bookActionListLoadingMore() async throws {
        let firstPage = ActionListFixtures.todos(from: 1, count: 20)
        let secondPage = ActionListFixtures.todos(from: 21, count: 5)
        let firstGate = UploadGate()
        let nextGate = UploadGate()
        let api = GatedActionsAPI(
            base: FakeActionsAPI(todo: [
                .success(ActionListFixtures.page(firstPage, nextCursor: "c1", todo: 25, done: 0)),
                .success(ActionListFixtures.page(secondPage, nextCursor: nil, todo: 25, done: 0)),
            ]),
            firstPage: firstGate, nextPage: nextGate
        )
        let model = Self.bookActions(api)

        // 대조군: 첫 쪽을 받는 중
        let appearing = Task { await model.appear() }
        await firstGate.arrival()
        #expect(model.isLoadingMore == false)
        firstGate.open()
        await appearing.value
        let lastID = try #require(model.todoRows.last?.id)
        #expect(lastID == "act_20")

        let loading = Task { await model.rowDidAppear(id: lastID) }
        await nextGate.arrival()

        #expect(model.isLoadingMore == true)

        nextGate.open()
        await loading.value

        #expect(model.isLoadingMore == false)
        #expect(model.todoRows.count == 25)
        #expect(api.base.listCalls.last == ActionListCall(status: .todo, bookId: "bk_1", cursor: "c1", limit: 20))

        // 대조군: 다음 쪽이 없음
        let control = Self.bookActions(
            GatedActionsAPI(
                base: FakeActionsAPI(todo: [
                    .success(ActionListFixtures.page(firstPage, nextCursor: nil, todo: 20, done: 0))
                ])))
        await control.appear()
        let controlLastID = try #require(control.todoRows.last?.id)
        await control.rowDidAppear(id: controlLastID)

        #expect(control.isLoadingMore == false)
    }

    // MARK: 도우미

    private static func picker(_ booksAPI: any BooksAPI, finishedBookCount: Int = 0) -> BookPickerModel {
        BookPickerModel(
            store: DataStore(booksAPI: booksAPI),
            sessionStartAPI: FakeSessionStartAPI(.started(sessionId: "se_new")),
            finishedBookCount: finishedBookCount
        )
    }

    private static func bookActions(_ actionsAPI: GatedActionsAPI) -> ActionListModel {
        let now = ActionListFixtures.now
        return ActionListModel(
            store: DataStore(actionsAPI: actionsAPI),
            bookId: "bk_1",
            now: { now },
            timeZone: ActionListFixtures.seoul
        )
    }
}
