import APIClient
import Foundation
import Observation
import Testing

@testable import Chaekmeokja

/// 책을 보이는 화면 4개(서재, 책 고르기, 내 문장 책 시트, S15)가 한 `DataStore`를 읽는지(SEO-158).
/// 한 곳에서 책을 고치거나 지우면 다른 화면이 다시 받지 않고 새 값을 보인다.
@Suite
@MainActor
struct DataStoreBookScreensTests {
    // MARK: - 화면 모델이 DataStore를 읽음

    @Test(
        "LIB-01 서재가 store로 읽는 책 bk_1·bk_2와 다 읽은 책 bk_3 → 다른 곳에서 updateBook(bk_2·bk_3 제목) → 표지·다 읽은 책 줄이 새 제목, deleteBook(bk_2) → 표지 [bk_1], GET /library 1번. 대조군: store가 모를 때는 GET /library 제목"
    )
    func libraryReadsBooksFromStore() async throws {
        let directory = TestDirectory()
        let defaults = TestDefaults()
        defer {
            directory.tearDown()
            defaults.tearDown()
        }
        let server = StoreFakeBookServer()
        let store = StoreBookFixtures.store(server)
        let libraryAPI = FakeLibraryAPI(.success(StoreBookFixtures.library))
        let model = Self.library(store, libraryAPI: libraryAPI, directory: directory, defaults: defaults)
        await model.onAppear()

        // 대조군: store가 아직 모르는 책은 서재 응답의 제목.
        #expect(model.coverBooks.map(\.title) == ["아주 작은 습관의 힘", "데미안"])

        await model.expandFinishedBooks()
        try #require(model.finishedBooks.map(\.id) == ["bk_3"])
        #expect(server.listStatuses == [.finished])

        _ = try await store.updateBook(id: "bk_2", title: "새 제목", author: .keep, status: nil)
        _ = try await store.updateBook(id: "bk_3", title: "다 읽은 새 제목", author: .keep, status: nil)

        #expect(model.coverBooks.map(\.id) == ["bk_1", "bk_2"])
        #expect(model.coverBooks.map(\.title) == ["아주 작은 습관의 힘", "새 제목"])
        #expect(model.finishedBooks.map(\.title) == ["다 읽은 새 제목"])

        try await store.deleteBook(id: "bk_2")

        #expect(model.coverBooks.map(\.id) == ["bk_1"])
        #expect(libraryAPI.callCount == 1)
        #expect(server.listStatuses == [.finished])
    }

    @Test(
        "LIB-02 책 고르기가 store로 마지막 책 bk_1·읽는 중 [bk_2] → 다른 곳에서 updateBook(bk_1 \"새 제목\") → lastReadBook 제목 \"새 제목\", deleteBook(bk_2) → readingBooks [], GET 0번 더. 대조군: 다 읽은 책 펼침은 store로 [bk_3]"
    )
    func bookPickerReadsBooksFromStore() async throws {
        let server = StoreFakeBookServer()
        let store = StoreBookFixtures.store(server)
        let model = BookPickerModel(
            store: store,
            sessionStartAPI: FakeSessionStartAPI(.started(sessionId: "ses_1")),
            finishedBookCount: 1,
            onStarted: { _ in },
            onAddBook: {}
        )
        await model.onAppear()
        try #require(model.lastReadBook?.id == "bk_1")
        #expect(model.lastReadBook?.title == "아주 작은 습관의 힘")
        #expect(model.readingBooks.map(\.id) == ["bk_2"])
        #expect(server.listStatuses == [.reading])

        // 대조군: 다 읽은 책도 store로 받는다.
        await model.expandFinished()
        #expect(model.finishedBooks.map(\.id) == ["bk_3"])
        #expect(server.listStatuses == [.reading, .finished])
        let getsBefore = server.getCount

        _ = try await store.updateBook(id: "bk_1", title: "새 제목", author: .keep, status: nil)

        #expect(model.lastReadBook?.title == "새 제목")
        #expect(model.readingBooks.map(\.title) == ["데미안"])

        try await store.deleteBook(id: "bk_2")

        #expect(model.readingBooks.isEmpty)
        #expect(model.lastReadBook?.id == "bk_1")
        #expect(server.getCount == getsBefore)
    }

    @Test(
        "MY-02 S12 책 시트가 store로 [bk_1, bk_2] → 다른 곳에서 updateBook(bk_2 \"새 제목\") → bookOptions 제목·hl_4 출처 \"새 제목, 4쪽\", GET 0번 더. 대조군: bk_1 줄과 출처는 그대로"
    )
    func mySentencesReadsBooksFromStore() async throws {
        let server = StoreFakeBookServer()
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreBookFixtures.store(server, highlights: highlights)
        let model = Self.mySentences(store)
        await model.onAppear()
        try #require(model.bookOptions.map(\.title) == ["아주 작은 습관의 힘", "데미안"])
        #expect(server.callCount(.all) == 1)
        #expect(model.rows.map(\.source) == ["아주 작은 습관의 힘, 1쪽", "아주 작은 습관의 힘, 2쪽", "아주 작은 습관의 힘, 3쪽", "데미안, 4쪽"])
        let bookGets = server.getCount
        let highlightLists = highlights.callCount(.list)

        _ = try await store.updateBook(id: "bk_2", title: "새 제목", author: .keep, status: nil)

        #expect(model.bookOptions.map(\.bookId) == ["bk_1", "bk_2"])
        #expect(model.bookOptions.map(\.title) == ["아주 작은 습관의 힘", "새 제목"])
        #expect(model.rows.map(\.source) == ["아주 작은 습관의 힘, 1쪽", "아주 작은 습관의 힘, 2쪽", "아주 작은 습관의 힘, 3쪽", "새 제목, 4쪽"])
        #expect(server.getCount == bookGets)
        #expect(highlights.callCount(.list) == highlightLists)
    }

    @Test(
        "LIB-04 S15가 store로 bk_1을 엶 → 다른 곳에서 updateBook(bk_1 \"새 제목\", 저자 지움) → title \"새 제목\", 저자 줄 없음, GET /books/{id} 0번 더. 대조군: 고치기 전에는 옛 제목·저자"
    )
    func bookDetailReadsBookFromStore() async throws {
        let server = StoreFakeBookServer()
        let store = StoreBookFixtures.store(server, actions: Self.emptyActions())
        let model = Self.bookDetail(store)
        await model.onAppear()

        // 대조군: 고치기 전.
        try #require(model.title == "아주 작은 습관의 힘")
        #expect(model.authorText == "제임스 클리어")
        #expect(server.detailIDs == ["bk_1"])

        _ = try await store.updateBook(id: "bk_1", title: "새 제목", author: .clear, status: nil)

        #expect(model.title == "새 제목")
        #expect(model.book?.title == "새 제목")
        #expect(model.authorText == nil)
        #expect(server.detailIDs == ["bk_1"])
    }

    // MARK: - 화면끼리

    @Test(
        "LIB-05 서재·S12·S15가 한 store를 씀, S15에서 bk_1 제목을 \"새 제목\"으로 저장 → 다시 받은 GET이 오기 전에 서재 표지·S12 책 시트·S12 출처가 \"새 제목\". 대조군: 저장 전에는 옛 제목, bk_2 \"데미안\" 그대로",
        .timeLimit(.minutes(1))
    )
    func editShowsOnOtherScreensBeforeRefetch() async throws {
        let directory = TestDirectory()
        let defaults = TestDefaults()
        defer {
            directory.tearDown()
            defaults.tearDown()
        }
        let server = StoreFakeBookServer()
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreBookFixtures.store(server, highlights: highlights, actions: Self.emptyActions())
        let library = Self.library(
            store, libraryAPI: FakeLibraryAPI(.success(StoreBookFixtures.library)), directory: directory,
            defaults: defaults)
        let mySentences = Self.mySentences(store)
        let detail = Self.bookDetail(store)
        await library.onAppear()
        await mySentences.onAppear()
        await detail.onAppear()

        // 대조군: 저장 전.
        #expect(library.coverBooks.map(\.title) == ["아주 작은 습관의 힘", "데미안"])
        #expect(mySentences.bookOptions.map(\.title) == ["아주 작은 습관의 힘", "데미안"])
        #expect(mySentences.rows.first?.source == "아주 작은 습관의 힘, 1쪽")

        // 이제부터 오는 GET은 풀 때까지 돌아오지 않는다.
        server.holdFromNextCall(.list, .all, .detail)
        highlights.holdFromNextCall(.list, .detail)
        detail.startEditing()
        detail.editTitle = "새 제목"
        let saving = Task { await detail.saveEdit() }
        await server.arrival(.update, calls: 1)
        await Self.waitUntil {
            library.coverBooks.map(\.title) == ["새 제목", "데미안"]
                && mySentences.bookOptions.map(\.title) == ["새 제목", "데미안"]
        }

        #expect(server.updateCalls.map(\.title) == ["새 제목"])
        #expect(library.coverBooks.map(\.title) == ["새 제목", "데미안"])
        #expect(mySentences.bookOptions.map(\.title) == ["새 제목", "데미안"])
        #expect(mySentences.rows.first?.source == "새 제목, 1쪽")
        #expect(mySentences.rows.last?.source == "데미안, 4쪽")
        #expect(detail.title == "새 제목")

        server.releaseAll()
        highlights.releaseAll()
        await saving.value
        #expect(library.coverBooks.map(\.title) == ["새 제목", "데미안"])
        #expect(mySentences.bookOptions.map(\.title) == ["새 제목", "데미안"])
    }

    @Test(
        "LIB-06 S12·S15가 한 store를 씀, S15에서 bk_1을 지움 → 다시 받기 전에 S12 줄 [hl_4]. 대조군: 지우기 전 [hl_1, hl_2, hl_3, hl_4], 다른 책 bk_2의 hl_4는 남음",
        .timeLimit(.minutes(1))
    )
    func deleteDropsBookHighlightsFromMySentences() async throws {
        let server = StoreFakeBookServer()
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreBookFixtures.store(server, highlights: highlights, actions: Self.emptyActions())
        let mySentences = Self.mySentences(store)
        let deleted = Counter()
        let detail = Self.bookDetail(store, onDeleted: { deleted.count += 1 })
        await mySentences.onAppear()
        await detail.onAppear()

        // 대조군: 지우기 전.
        #expect(mySentences.rows.map(\.id) == ["hl_1", "hl_2", "hl_3", "hl_4"])

        server.holdFromNextCall(.list, .all, .detail)
        highlights.holdFromNextCall(.list, .detail)
        detail.startDelete()
        let deleting = Task { await detail.confirmDelete() }
        await server.arrival(.delete, calls: 1)
        await Self.waitUntil { mySentences.rows.map(\.id) == ["hl_4"] }

        #expect(server.deleteIDs == ["bk_1"])
        #expect(mySentences.rows.map(\.id) == ["hl_4"])
        #expect(mySentences.rows.map(\.text) == ["문장 4"])
        #expect(store.isBookDeleted(id: "bk_1"))

        server.releaseAll()
        highlights.releaseAll()
        await deleting.value
        #expect(deleted.count == 1)
        #expect(mySentences.rows.map(\.id) == ["hl_4"])
    }

    @Test(
        "LIB-06 S15에서 bk_1 지우기가 409 BOOK_HAS_OPEN_SESSION → S12 줄 [hl_1, hl_2, hl_3, hl_4] 그대로, 알림을 띄움, onDeleted 0번. 대조군: 다시 지우기 204는 [hl_4]"
    )
    func deleteConflictKeepsMySentences() async throws {
        let server = StoreFakeBookServer()
        let store = StoreBookFixtures.store(server, actions: Self.emptyActions())
        let mySentences = Self.mySentences(store)
        let deleted = Counter()
        let detail = Self.bookDetail(store, onDeleted: { deleted.count += 1 })
        await mySentences.onAppear()
        await detail.onAppear()

        server.scriptDelete(.failure(StoreBookFixtures.openSession))
        detail.startDelete()
        await detail.confirmDelete()

        #expect(server.deleteIDs == ["bk_1"])
        #expect(detail.openSessionAlert != nil)
        #expect(mySentences.rows.map(\.id) == ["hl_1", "hl_2", "hl_3", "hl_4"])
        #expect(!store.isBookDeleted(id: "bk_1"))
        #expect(detail.title == "아주 작은 습관의 힘")
        #expect(deleted.count == 0)

        // 대조군
        detail.dismissAlert()
        detail.startDelete()
        await detail.confirmDelete()
        #expect(mySentences.rows.map(\.id) == ["hl_4"])
        #expect(deleted.count == 1)
    }

    // MARK: - 옛 알림

    @Test(
        "LIB-05 S15 저장·상태 바꾸기·지우기가 성공할 때마다 옛 알림 onBookChanged를 1번씩 부름(3번), onDeleted 1번. 대조군: 409 저장은 부르지 않음"
    )
    func oldNotificationStillFires() async throws {
        let server = StoreFakeBookServer()
        let store = StoreBookFixtures.store(server, actions: Self.emptyActions())
        let changed = Counter()
        let deleted = Counter()
        let detail = Self.bookDetail(
            store, onBookChanged: { changed.count += 1 }, onDeleted: { deleted.count += 1 })
        await detail.onAppear()

        // 대조군: 실패한 저장은 알리지 않는다.
        server.scriptUpdate(.failure(StoreBookFixtures.duplicate))
        detail.startEditing()
        detail.editTitle = "데미안"
        await detail.saveEdit()
        #expect(detail.editTitleError != nil)
        #expect(changed.count == 0)

        detail.editTitle = "새 제목"
        await detail.saveEdit()
        #expect(changed.count == 1)

        await detail.toggleBookStatus()
        #expect(server.updateCalls.last?.status == .finished)
        #expect(changed.count == 2)

        detail.startDelete()
        await detail.confirmDelete()
        #expect(changed.count == 3)
        #expect(deleted.count == 1)
    }

    // MARK: - 도우미

    @MainActor
    private final class Counter {
        var count = 0
    }

    /// 조건이 참이 될 때까지 기다린다. 시계로 기다리지 않고 `@Observable` 값이 바뀔 때마다 다시 본다.
    /// 오지 않으면 끝나지 않으니, 부르는 테스트에 `.timeLimit`를 둔다.
    private static func waitUntil(_ condition: @escaping @MainActor () -> Bool) async {
        while !condition() {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                withObservationTracking {
                    _ = condition()
                } onChange: {
                    continuation.resume()
                }
            }
        }
    }

    private static func library(
        _ store: DataStore, libraryAPI: FakeLibraryAPI, directory: TestDirectory, defaults: TestDefaults
    ) -> LibraryModel {
        LibraryModel(
            libraryAPI: libraryAPI,
            cache: LibraryCache(directory: directory.url),
            userID: LibraryFixtures.userA,
            isSignedIn: { true },
            bookAddAPI: NoBookAddAPI(),
            bookTitleMaxLength: nil,
            bookAuthorMaxLength: nil,
            openReviewCard: { _, _ in },
            sessionStartAPI: NoSessionStartAPI(),
            presentSession: { _ in },
            isCovered: { false },
            guideStore: GuideStore(defaults: defaults.defaults),
            store: store
        )
    }

    private static func mySentences(_ store: DataStore) -> MySentencesModel {
        let now = StoreFixtures.now
        return MySentencesModel(
            store: store, bookId: nil, now: { now }, timeZone: StoreFixtures.seoul, searchDelay: .milliseconds(300))
    }

    /// S15가 부르는 해보기 칸의 빈 가짜.
    private static func emptyActions() -> FakeActionsAPI {
        FakeActionsAPI(
            todo: [.success(BookDetailFixtures.emptyActions)], done: [.success(BookDetailFixtures.emptyActions)])
    }

    private static func bookDetail(
        _ store: DataStore,
        onBookChanged: @escaping @MainActor () -> Void = {},
        onDeleted: @escaping @MainActor () -> Void = {}
    ) -> BookDetailModel {
        let now = StoreFixtures.now
        return BookDetailModel(
            id: "bk_1",
            store: store,
            titleMaxLength: nil,
            authorMaxLength: nil,
            openRoute: { _ in },
            onBookChanged: onBookChanged,
            onDeleted: onDeleted,
            now: { now },
            timeZone: StoreFixtures.seoul,
            sessionStartAPI: NoSessionStartAPI(),
            presentSession: { _ in }
        )
    }
}
