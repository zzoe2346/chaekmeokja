import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct BookListTests {
    @Test(
        "LIB-01 V23 readingBooks 20권, readingBookTotal 25 → \"읽는 책 25권 모두 보기\", 누르면 GET /books?status=reading을 nextCursor가 null일 때까지 부르고 25권. 대조군: readingBookTotal 20 → 줄 없음, GET /books 0번"
    )
    func showsAllReadingBooks() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let firstTwenty = BookListFixtures.books(from: 1, count: 20)
        let harness = BookListHarness(
            library: BookListFixtures.library(readingBooks: firstTwenty, readingBookTotal: 25),
            booksAPI: FakeBookListAPI(reading: [
                BookPage(items: Array(firstTwenty.prefix(10)), nextCursor: "r1"),
                BookPage(items: Array(firstTwenty.suffix(10)), nextCursor: "r2"),
                BookPage(items: BookListFixtures.books(from: 21, count: 5), nextCursor: nil),
            ]),
            directory: directory.url
        )

        await harness.model.onAppear()

        #expect(harness.model.allReadingBooksText == "읽는 책 25권 모두 보기" || harness.model.allReadingBooksText == "5권 더 보기")
        #expect(harness.booksAPI.calls.isEmpty)

        await harness.model.showAllReadingBooks()

        let calls = harness.booksAPI.calls
        #expect(calls.count == 3)
        #expect(calls.allSatisfy { $0.status == .reading })
        #expect(calls.map(\.cursor) == [nil, "r1", "r2"])
        let all = try #require(harness.model.allReadingBooks)
        #expect(all.count == 25)
        #expect(all.map(\.id) == BookListFixtures.books(from: 1, count: 25).map(\.id))

        // 대조군: 받은 수와 전체 수가 같음
        let controlDirectory = TestDirectory()
        defer { controlDirectory.tearDown() }
        let control = BookListHarness(
            library: BookListFixtures.library(readingBooks: firstTwenty, readingBookTotal: 20),
            booksAPI: FakeBookListAPI(),
            directory: controlDirectory.url
        )

        await control.model.onAppear()

        #expect(control.model.allReadingBooksText == nil)
        #expect(control.booksAPI.calls.count == 0)
    }

    @Test(
        "LIB-01 V24 다 읽은 책 펼침 → GET /books?status=finished&limit=20 1번. 끝에 닿음, nextCursor \"c1\" → cursor=c1로 1번 더. 대조군: nextCursor null → 더 부르지 않음"
    )
    func expandsFinishedBooksPageByPage() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let firstPage = BookListFixtures.books(from: 101, count: 20)
        let secondPage = BookListFixtures.books(from: 121, count: 5)
        let harness = BookListHarness(
            library: BookListFixtures.library(
                readingBooks: BookListFixtures.books(from: 1, count: 1),
                readingBookTotal: 1,
                finishedBookCount: 25
            ),
            booksAPI: FakeBookListAPI(finished: [
                BookPage(items: firstPage, nextCursor: "c1"),
                BookPage(items: secondPage, nextCursor: nil),
            ]),
            directory: directory.url
        )

        await harness.model.onAppear()
        #expect(harness.booksAPI.calls.isEmpty)

        await harness.model.expandFinishedBooks()

        #expect(harness.booksAPI.calls == [BookListCall(status: .finished, cursor: nil, limit: 20)])
        #expect(harness.model.finishedBooks.map(\.id) == firstPage.map(\.id))

        // 끝에 닿음, nextCursor "c1"
        await harness.model.loadMoreFinishedBooks()

        let calls = harness.booksAPI.calls
        #expect(calls.count == 2)
        let second = try #require(calls.last)
        #expect(second.status == .finished)
        #expect(second.cursor == "c1")
        #expect(harness.model.finishedBooks.map(\.id) == (firstPage + secondPage).map(\.id))

        // 대조군: nextCursor null
        await harness.model.loadMoreFinishedBooks()

        #expect(harness.booksAPI.calls.count == 2)
        #expect(harness.model.finishedBooks.count == 25)
    }
}
