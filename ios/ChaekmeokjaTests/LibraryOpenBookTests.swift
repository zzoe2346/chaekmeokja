import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct LibraryOpenBookTests {
    @Test("LIB-01 V31 읽는 책 카드 누름 → .book(그 책 id) / \"모두 보기\"로 펼친 읽는 책 줄 → 같음 / 다 읽은 책 줄 → 같음")
    func everyBookRowOpensBookDetail() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let firstReading = BookListFixtures.books(from: 1, count: 1)
        let harness = BookListHarness(
            library: BookListFixtures.library(readingBooks: firstReading, readingBookTotal: 3, finishedBookCount: 1),
            booksAPI: FakeBookListAPI(
                reading: [BookPage(items: BookListFixtures.books(from: 1, count: 3), nextCursor: nil)],
                finished: [
                    BookPage(
                        items: [Book(id: "bk_7", title: "어린 왕자", author: nil, highlightCount: 3)], nextCursor: nil)
                ]
            ),
            directory: directory.url
        )
        await harness.model.onAppear()
        #expect(harness.model.path.isEmpty)

        // 읽는 책 카드
        let card = try #require(harness.model.readingBooks.first)
        #expect(card.id == "bk_1")
        harness.model.openBook(id: card.id)
        #expect(harness.model.path.last == AppRoute.book("bk_1"))
        #expect(harness.model.path.count == 1)

        // "모두 보기"로 펼친 읽는 책 줄
        await harness.model.showAllReadingBooks()
        let expanded = try #require(harness.model.allReadingBooks)
        #expect(expanded.map(\.id) == ["bk_1", "bk_2", "bk_3"])
        harness.model.openBook(id: expanded[2].id)
        #expect(harness.model.path.last == AppRoute.book("bk_3"))

        // 다 읽은 책 줄
        await harness.model.expandFinishedBooks()
        let finished = try #require(harness.model.finishedBooks.first)
        #expect(finished.id == "bk_7")
        harness.model.openBook(id: finished.id)
        #expect(harness.model.path.last == AppRoute.book("bk_7"))
    }
}
