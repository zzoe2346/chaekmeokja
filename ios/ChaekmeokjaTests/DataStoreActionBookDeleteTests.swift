import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 해보기 탭 전체 목록으로만 받은 해보기도 책을 지우면 빠지는지(SEO-159). (위험: 부분실패)
///
/// 문장을 받지 않아 store가 출처 문장의 책을 모를 때도, 출처 책 제목으로 그 책의 해보기를 가린다.
@Suite
@MainActor
struct DataStoreActionBookDeleteTests {
    @Test(
        "LIB-06 책 bk_1·bk_2를 받고 해보기는 bookId 없이 받음(문장은 받지 않음) → deleteBook(bk_1) → bk_1 출처 act_1·act_2·act_3 nil. 대조군: bk_2 출처 act_4는 남음"
    )
    func deleteBookDropsActionsLoadedWithoutBook() async throws {
        let actions = StoreFakeActionServer()
        let books = StoreFakeBookServer()
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreActionFixtures.store(actions, books: books, highlights: highlights)
        _ = try await store.loadBooks(status: .reading, cursor: nil, limit: nil)
        _ = try await store.loadActions(status: .todo, bookId: nil, cursor: nil, limit: 20)
        _ = try await store.loadActions(status: .done, bookId: nil, cursor: nil, limit: 20)
        try #require(store.book(id: "bk_1") != nil)
        try #require(store.book(id: "bk_2") != nil)
        for id in ["act_1", "act_2", "act_3", "act_4"] {
            try #require(store.action(id: id) != nil, "\(id)")
        }
        // 문장은 받지 않았다.
        #expect(highlights.callCount(.list) == 0)
        #expect(highlights.callCount(.detail) == 0)
        #expect(actions.listCalls.allSatisfy { $0.bookId == nil })

        try await store.deleteBook(id: "bk_1")

        #expect(books.deleteIDs == ["bk_1"])
        for id in ["act_1", "act_2", "act_3"] {
            #expect(store.action(id: id) == nil, "\(id)")
        }

        // 대조군: 다른 책의 해보기는 남는다.
        #expect(store.action(id: "act_4")?.content == "일기 쓰기")
        #expect(store.book(id: "bk_2")?.title == "데미안")
    }
}
