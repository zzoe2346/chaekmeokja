import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// `DataStoreFollowUpTests`가 쓰는 가짜(SEO-161).

/// 연관 있는 문장(`GET /highlights/{id}/similar`)을 돌려주는 문장 상세 가짜.
/// 상세(`GET /highlights/{id}`)는 `StoreFakeHighlightServer`에 넘겨 같은 서버 상태로 답한다.
final class SimilarHighlightServer: HighlightDetailAPI, Sendable {
    let base: StoreFakeHighlightServer
    private let items: [SimilarHighlight]
    private let similarCalls = Mutex(0)

    init(base: StoreFakeHighlightServer, similar items: [SimilarHighlight]) {
        self.base = base
        self.items = items
    }

    /// `GET /highlights/{id}/similar` 호출 수.
    var similarCount: Int { similarCalls.withLock { $0 } }

    func detail(id: String) async throws -> HighlightDetail {
        try await base.detail(id: id)
    }

    func similar(id: String) async throws -> [SimilarHighlight] {
        similarCalls.withLock { $0 += 1 }
        return items
    }
}

enum FollowUpFixtures {
    /// `hl_2`의 연관 있는 문장 `hl_3`, `hl_4`. 글은 `StoreFixtures.highlights`와 같다.
    static let similar: [SimilarHighlight] = [
        SimilarHighlight(id: "hl_3", text: "문장 3", bookId: "bk_1", bookTitle: StoreFixtures.bookOne.title, page: 3),
        SimilarHighlight(id: "hl_4", text: "문장 4", bookId: "bk_2", bookTitle: StoreFixtures.bookTwo.title, page: 4),
    ]

    /// 문장·책·해보기 서버를 모두 넘긴 `DataStore`. 문장 상세는 연관 있는 문장을 돌려주는 가짜.
    @MainActor
    static func store(
        highlights: StoreFakeHighlightServer,
        detail: SimilarHighlightServer,
        books: StoreFakeBookServer = StoreFakeBookServer(),
        actions: StoreFakeActionServer = StoreFakeActionServer()
    ) -> DataStore {
        DataStore(
            highlightsAPI: highlights, highlightDetailAPI: detail, highlightEditAPI: highlights,
            booksAPI: books, allBooksAPI: books, bookDetailAPI: books, bookEditAPI: books, actionsAPI: actions)
    }

    /// `bk_1` 상세에 문장 수만 바꾼 것.
    static func bookOne(highlightCount: Int) -> BookDetail {
        var book = StoreBookFixtures.books[0]
        book.highlightCount = highlightCount
        return book
    }
}
