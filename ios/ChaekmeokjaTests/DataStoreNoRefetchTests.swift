import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 화면 사이 알림을 없앤 뒤(SEO-161), 한 화면에서 고치거나 지우면 다른 화면이 서버에 다시 묻지 않는지.
/// 책 상세(S15), 내 문장(S12), 문장 상세(S13)가 한 `DataStore`를 같이 쓴다.
@Suite
@MainActor
struct DataStoreNoRefetchTests {
    @Test(
        "SEO-161 V3 S15·S12·S13이 한 store를 씀, S13에서 hl_2를 \"고친 글\"로 저장 → GET /highlights 0번 더, S15·S12 줄이 \"고친 글\", 그 뒤 S15가 다시 보여도 0번 더. 대조군: 처음 열 때 S15·S12가 1번씩"
    )
    func editDoesNotRefetchHighlights() async throws {
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let books = StoreFakeBookServer()
        let store = StoreActionFixtures.store(StoreFakeActionServer(), books: books, highlights: highlights)
        let book = Self.bookDetail(store)
        let mySentences = Self.mySentences(store)
        let detail = Self.highlightDetail(store, id: "hl_2")
        await book.onAppear()
        await mySentences.onAppear()
        await detail.onAppear()

        // 대조군: 처음 열 때는 각자 1번.
        #expect(highlights.listCalls.filter { $0.bookId == "bk_1" }.count == 1)
        #expect(highlights.listCalls.filter { $0.bookId == nil }.count == 1)
        #expect(highlights.callCount(.list) == 2)
        try #require(book.highlightRows.map(\.text) == ["문장 1", "문장 2", "문장 3"])
        try #require(mySentences.rows.map(\.text) == ["문장 1", "문장 2", "문장 3", "문장 4"])

        detail.startEdit()
        detail.editText = "고친 글"
        await detail.saveEdit()

        #expect(highlights.editCalls.map(\.text) == ["고친 글"])
        #expect(detail.detail?.text == "고친 글")
        #expect(highlights.callCount(.list) == 2)
        #expect(book.highlightRows.map(\.text) == ["문장 1", "고친 글", "문장 3"])
        #expect(mySentences.rows.map(\.text) == ["문장 1", "고친 글", "문장 3", "문장 4"])

        await book.didBecomeVisible()

        #expect(highlights.callCount(.list) == 2)
        #expect(book.highlightRows.map(\.text) == ["문장 1", "고친 글", "문장 3"])
    }

    @Test(
        "SEO-161 V4 S15·S13이 한 store를 씀, S13에서 hl_2를 지움 → S15가 안 보이는 동안 GET /books/{id} 0번 더, S15가 다시 보이면 1번 더, 줄 [hl_1, hl_3]. 대조군: 처음 열 때 1번"
    )
    func deleteRefetchesBookOnlyWhenVisible() async throws {
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let books = StoreFakeBookServer()
        let store = StoreActionFixtures.store(StoreFakeActionServer(), books: books, highlights: highlights)
        let book = Self.bookDetail(store)
        let detail = Self.highlightDetail(store, id: "hl_2")
        await book.onAppear()
        await detail.onAppear()

        // 대조군: 처음 열 때 1번.
        #expect(books.detailIDs == ["bk_1"])
        try #require(book.highlightRows.map(\.id) == ["hl_1", "hl_2", "hl_3"])

        detail.startDelete()
        await detail.confirmDelete()

        #expect(highlights.deleteIDs == ["hl_2"])
        #expect(books.detailIDs == ["bk_1"])

        await book.didBecomeVisible()

        #expect(books.detailIDs == ["bk_1", "bk_1"])
        #expect(book.highlightRows.map(\.id) == ["hl_1", "hl_3"])
    }

    @Test(
        "SEO-161 V5 S13에서 hl_2를 지운 뒤 S15가 두 번 다시 보임 → GET /books/{id} 1번만 더(두 번째는 0번). 대조군: 첫 번째는 1번 더"
    )
    func deleteRefetchesBookOnce() async throws {
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let books = StoreFakeBookServer()
        let store = StoreActionFixtures.store(StoreFakeActionServer(), books: books, highlights: highlights)
        let book = Self.bookDetail(store)
        let detail = Self.highlightDetail(store, id: "hl_2")
        await book.onAppear()
        await detail.onAppear()
        try #require(books.detailIDs == ["bk_1"])

        detail.startDelete()
        await detail.confirmDelete()
        try #require(highlights.deleteIDs == ["hl_2"])

        // 대조군: 첫 번째로 다시 보이면 1번 더.
        await book.didBecomeVisible()
        #expect(books.detailIDs == ["bk_1", "bk_1"])

        await book.didBecomeVisible()
        #expect(books.detailIDs == ["bk_1", "bk_1"])
    }

    // MARK: - 도우미

    private static func bookDetail(_ store: DataStore) -> BookDetailModel {
        let now = StoreFixtures.now
        return BookDetailModel(
            id: "bk_1",
            store: store,
            titleMaxLength: nil,
            authorMaxLength: nil,
            openRoute: { _ in },
            onBookChanged: {},
            onDeleted: {},
            now: { now },
            timeZone: StoreFixtures.seoul,
            sessionStartAPI: NoSessionStartAPI(),
            presentSession: { _ in }
        )
    }

    private static func mySentences(_ store: DataStore) -> MySentencesModel {
        let now = StoreFixtures.now
        return MySentencesModel(
            store: store, bookId: nil, now: { now }, timeZone: StoreFixtures.seoul, searchDelay: .milliseconds(300))
    }

    private static func highlightDetail(_ store: DataStore, id: String) -> HighlightDetailModel {
        let now = StoreFixtures.now
        return HighlightDetailModel(id: id, store: store, now: { now }, timeZone: StoreFixtures.seoul)
    }
}
