import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 서재 목록 끝 펼침 줄: "다 읽은 책"과 "이어서 하기" 더 보기·접기(SEO-228).
@Suite
@MainActor
struct LibraryDisclosureRowTests {
    @Test(
        "SEO-228 V4 다 읽은 책 3권 → 이름 \"다 읽은 책\", 개수 \"3권\", 접근성 값 \"접힘\" / 누르면 \"펼침\", 다시 누르면 \"접힘\"으로 접힌다. 대조군: 다 읽은 책 0권 → 개수 nil"
    )
    func finishedRowExpandsAndCollapses() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookListHarness(
            library: BookListFixtures.library(
                readingBooks: BookListFixtures.books(from: 1, count: 1), readingBookTotal: 1, finishedBookCount: 3),
            booksAPI: FakeBookListAPI(finished: [
                BookPage(items: BookListFixtures.books(from: 101, count: 3), nextCursor: nil)
            ]),
            directory: directory.url
        )
        await harness.model.onAppear()
        let model = harness.model

        #expect(model.finishedTitleText == "다 읽은 책")
        #expect(model.finishedCountText == "3권")
        #expect(model.isFinishedExpanded == false)
        #expect(model.finishedAccessibilityValue == "접힘")

        await model.expandFinishedBooks()

        #expect(model.isFinishedExpanded == true)
        #expect(model.finishedAccessibilityValue == "펼침")

        // 다시 누르기: 접힘
        model.collapseFinishedBooks()

        #expect(model.isFinishedExpanded == false)
        #expect(model.finishedAccessibilityValue == "접힘")

        // 대조군: 다 읽은 책이 없으면 개수가 없다.
        let emptyDirectory = TestDirectory()
        defer { emptyDirectory.tearDown() }
        let none = BookListHarness(
            library: BookListFixtures.library(
                readingBooks: BookListFixtures.books(from: 1, count: 1), readingBookTotal: 1, finishedBookCount: 0),
            booksAPI: FakeBookListAPI(),
            directory: emptyDirectory.url
        )
        await none.model.onAppear()
        #expect(none.model.finishedCountText == nil)
    }

    @Test(
        "SEO-228 V7 이어서 하기 3개 → 2줄, 접기 없음 / 더 보기 → 3줄, 접기 있음 / 접기 → 2줄, 더 보기 다시. 대조군: 2개면 접기도 더 보기도 없다"
    )
    func pendingExpandsAndCollapses() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
            directory: directory.url
        )
        await harness.model.onAppear()
        let model = harness.model

        #expect(model.visiblePending.map(\.sessionId) == ["ses_3", "ses_2"])
        #expect(model.morePendingText != nil)
        #expect(model.showsCollapsePending == false)

        model.expandPending()

        #expect(model.visiblePending.map(\.sessionId) == ["ses_3", "ses_2", "ses_1"])
        #expect(model.morePendingText == nil)
        #expect(model.showsCollapsePending == true)

        model.collapsePending()

        #expect(model.visiblePending.map(\.sessionId) == ["ses_3", "ses_2"])
        #expect(model.showsCollapsePending == false)
        #expect(model.morePendingText != nil)

        // 대조군: 2개면 숨길 것이 없다.
        let twoDirectory = TestDirectory()
        defer { twoDirectory.tearDown() }
        let two = LibraryHarness(
            libraryAPI: FakeLibraryAPI(
                .success(LibraryFixtures.full(pending: [LibraryFixtures.review, LibraryFixtures.action]))),
            directory: twoDirectory.url
        )
        await two.model.onAppear()
        two.model.expandPending()
        #expect(two.model.visiblePending.count == 2)
        #expect(two.model.morePendingText == nil)
        #expect(two.model.showsCollapsePending == false)
    }
}
