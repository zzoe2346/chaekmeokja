import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 작은 표지(.s)를 그리는 책 줄 둘이 표지 그림 주소를 받는다. 책 추가의 같은 책 줄과 문장 탭의 책 거르기 줄.
/// 주소가 없는 책은 지금처럼 색 표지다.
@Suite
@MainActor
struct BookRowCoverPictureTests {
    private static let libraryCover = URL(string: "https://example.invalid/covers/bk_1.jpg")!
    private static let searchCover = URL(string: "https://example.invalid/covers/search.jpg")!

    private static func sheet(coverURL: @escaping @MainActor (String) -> URL?) -> BookAddModel {
        BookAddModel(
            bookAddAPI: FakeThrowingBookAddAPI(BookAddDuplicateFixtures.withBookId),
            titleMaxLength: 100,
            authorMaxLength: 100,
            coverURL: coverURL
        )
    }

    @Test(
        "책 추가 409 같은 책 bk_1, 서재의 bk_1에 표지 주소 → duplicateBook.coverURL == 서재 주소. 서재에 없고 검색 결과를 골랐으면 그 표지. 대조군: 둘 다 없으면 nil(색 표지)"
    )
    func duplicateRowCarriesCover() async throws {
        let library = Self.sheet { $0 == "bk_1" ? Self.libraryCover : nil }
        library.pick(FoundBook(title: "데미안", authors: ["헤르만 헤세"], coverUrl: Self.searchCover))
        await library.add()
        #expect(library.duplicateBook?.coverURL == URL(string: "https://example.invalid/covers/bk_1.jpg"))

        let searched = Self.sheet { _ in nil }
        searched.pick(FoundBook(title: "데미안", authors: ["헤르만 헤세"], coverUrl: Self.searchCover))
        await searched.add()
        #expect(searched.duplicateBook?.coverURL == URL(string: "https://example.invalid/covers/search.jpg"))

        // 대조군: 직접 입력이고 서재에도 주소가 없음
        let plain = Self.sheet { _ in nil }
        plain.title = "데미안"
        await plain.add()
        let duplicate = try #require(plain.duplicateBook)
        #expect(duplicate.coverURL == nil)
    }

    @Test("문장 탭 책 거르기 bk_1에 표지 주소 → 그 줄 coverURL == 주소. 대조군: 주소 없는 bk_2 → nil")
    func filterRowsCarryCover() async throws {
        var pictured = Book(id: "bk_1", title: "데미안", author: nil, highlightCount: 3)
        pictured.coverUrl = Self.libraryCover
        let books = BookPage(
            items: [pictured, Book(id: "bk_2", title: "나미야 잡화점", author: nil, highlightCount: 2)],
            nextCursor: nil
        )
        let harness = MySentencesFilterHarness(
            highlightsAPI: KeyedHighlightListAPI(
                fallback: .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3)))),
            booksAPI: FakeAllBooksAPI(.success(books))
        )
        await harness.model.openBookSheet()

        #expect(harness.model.bookOptions.map(\.bookId) == ["bk_1", "bk_2"])
        let covers = harness.model.bookOptions.map(\.coverURL)
        #expect(covers == [URL(string: "https://example.invalid/covers/bk_1.jpg"), nil])
    }
}
