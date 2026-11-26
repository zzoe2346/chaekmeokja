import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 다른 곳에서 지운 뒤 다시 보일 때(SEO-161 리뷰 후속).
/// 내 문장의 책 필터가 지운 책에 남지 않고, 같은 책을 두 번 지워도 문장 수를 보이는 화면이 매번 다시 받는다.
@Suite
@MainActor
struct DataStoreRepeatDeleteTests {
    @Test(
        "SEO-161 V67 S12에서 bk_1 필터를 건 뒤 다른 곳에서 store로 책 bk_1을 지움 → S12 onAppear에 필터가 모든 책(bookId nil, chipTitle \"모든 책\")으로 돌아가고 bookId 없는 GET /highlights 1번 더. 대조군: 다른 책 bk_2를 지우면 bk_1 필터 그대로"
    )
    func mySentencesFilterResetsWhenBookDeleted() async throws {
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let books = StoreFakeBookServer()
        let store = StoreBookFixtures.store(books, highlights: highlights)
        let model = Self.mySentences(store)
        await model.onAppear()
        await model.selectBook("bk_1")
        try #require(model.bookId == "bk_1")
        try #require(model.chipTitle == "아주 작은 습관의 힘")
        try #require(Self.allListCalls(highlights) == 1)

        // 대조군: 다른 책을 지움
        try await store.deleteBook(id: "bk_2")
        await model.onAppear()

        #expect(model.bookId == "bk_1")
        #expect(model.chipTitle == "아주 작은 습관의 힘")
        #expect(Self.allListCalls(highlights) == 1)

        try await store.deleteBook(id: "bk_1")
        await model.onAppear()

        #expect(model.bookId == nil)
        #expect(model.chipTitle == "모든 책")
        #expect(Self.allListCalls(highlights) == 2)
    }

    @Test(
        "SEO-161 V68 서재를 연 뒤 같은 책 bk_1의 문장 hl_1을 지움 → 서재 onAppear에 GET /library 1번 더, 다시 같은 책 hl_2를 지움 → onAppear에 GET /library 또 1번 더. 대조군: 지움 없이 onAppear → 0번 더"
    )
    func libraryRefetchesAfterEachDeleteInSameBook() async throws {
        let directory = TestDirectory()
        let defaults = TestDefaults()
        defer {
            directory.tearDown()
            defaults.tearDown()
        }
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreBookFixtures.store(StoreFakeBookServer(), highlights: highlights)
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        let libraryAPI = FakeLibraryAPI(.success(StoreBookFixtures.library))
        let model = Self.library(store, libraryAPI: libraryAPI, directory: directory, defaults: defaults)
        await model.onAppear()
        try #require(libraryAPI.callCount == 1)

        await model.onAppear()
        #expect(libraryAPI.callCount == 1)

        try await store.deleteHighlight(id: "hl_1")
        await model.onAppear()
        #expect(libraryAPI.callCount == 2)

        try await store.deleteHighlight(id: "hl_2")
        await model.onAppear()
        #expect(libraryAPI.callCount == 3)

        await model.onAppear()
        #expect(libraryAPI.callCount == 3)
    }

    @Test(
        "SEO-161 V68 S12를 연 뒤 같은 책 bk_1의 문장 hl_1을 지움 → S12 onAppear에 GET /books 1번 더, 다시 같은 책 hl_2를 지움 → onAppear에 GET /books 또 1번 더. 대조군: 지움 없이 onAppear → 0번 더"
    )
    func mySentencesRefetchesBooksAfterEachDeleteInSameBook() async throws {
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let books = StoreFakeBookServer()
        let store = StoreBookFixtures.store(books, highlights: highlights)
        let model = Self.mySentences(store)
        await model.onAppear()
        try #require(books.callCount(.all) == 1)

        await model.onAppear()
        #expect(books.callCount(.all) == 1)

        try await store.deleteHighlight(id: "hl_1")
        await model.onAppear()
        #expect(books.callCount(.all) == 2)

        try await store.deleteHighlight(id: "hl_2")
        await model.onAppear()
        #expect(books.callCount(.all) == 3)

        await model.onAppear()
        #expect(books.callCount(.all) == 3)
    }

    // MARK: - 도우미

    /// 내 문장이 부르는 `GET /highlights`(책 없이)의 수.
    private static func allListCalls(_ server: StoreFakeHighlightServer) -> Int {
        server.listCalls.filter { $0.bookId == nil }.count
    }

    private static func mySentences(_ store: DataStore) -> MySentencesModel {
        let now = StoreFixtures.now
        return MySentencesModel(
            store: store, bookId: nil, now: { now }, timeZone: StoreFixtures.seoul, searchDelay: .milliseconds(300))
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
}
