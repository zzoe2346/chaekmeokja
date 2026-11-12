import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct LibraryCoverTests {
    @Test("IOS-20 V7 전체 3권·받은 2권 → 모두 보기, 누르면 표지 3개. 전체 2권 → 없음")
    func showsAllReadingCovers() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let firstTwo = BookListFixtures.books(from: 1, count: 2)
        let third = Book(id: "bk_3", title: "책 3", author: nil, highlightCount: 4)
        let harness = BookListHarness(
            library: BookListFixtures.library(readingBooks: firstTwo, readingBookTotal: 3),
            booksAPI: FakeBookListAPI(reading: [
                BookPage(items: firstTwo, nextCursor: "r1"),
                BookPage(items: [third], nextCursor: nil),
            ]),
            directory: directory.url
        )

        await harness.model.onAppear()

        #expect(harness.model.showsAllReadingButton == true)
        #expect(harness.model.coverBooks.map(\.id) == ["bk_1", "bk_2"])
        #expect(harness.booksAPI.calls.isEmpty)

        await harness.model.showAllReadingBooks()

        let calls = harness.booksAPI.calls
        #expect(calls.count == 2)
        #expect(calls.allSatisfy { $0.status == .reading })
        #expect(calls.map(\.cursor) == [nil, "r1"])
        let covers = harness.model.coverBooks
        #expect(covers.count == 3)
        #expect(covers.map(\.id) == ["bk_1", "bk_2", "bk_3"])
        let four = try #require(covers.first { $0.id == "bk_3" })
        #expect(["문장 4", "문장 4개"].contains(four.captionText))
        #expect(four.title == "책 3")
        for cover in covers {
            #expect(cover.paletteIndex == BookCoverPalette.index(for: cover.id))
        }
        #expect(harness.model.showsAllReadingButton == false)

        // 대조군: 받은 수와 전체 수가 같음
        let controlDirectory = TestDirectory()
        defer { controlDirectory.tearDown() }
        let control = BookListHarness(
            library: BookListFixtures.library(readingBooks: firstTwo, readingBookTotal: 2),
            booksAPI: FakeBookListAPI(),
            directory: controlDirectory.url
        )

        await control.model.onAppear()

        #expect(control.model.showsAllReadingButton == false)
        #expect(control.model.coverBooks.count == 2)
        #expect(control.booksAPI.calls.isEmpty)
    }

    @Test("IOS-20 V8 coverLayout은 접근성 크기가 아니면 carousel, 접근성 크기면 list")
    func coverLayoutBySize() {
        #expect(LibraryModel.coverLayout(isAccessibilitySize: false) == .carousel)
        #expect(LibraryModel.coverLayout(isAccessibilitySize: true) == .list)
    }
}
