import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 서재(S04)의 펼치기·접기가 바뀔 때마다 한 번 움직이는지(SEO-212).
@Suite
@MainActor
struct LibraryMotionTests {
    @Test("이어서 하기 3개 중 2줄 → \"1개 더 보기\" 누름 → 3줄, 움직임 1번")
    func expandPendingMovesOnce() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())), directory: directory.url)
        await harness.model.onAppear()
        try #require(harness.model.visiblePending.count == 2)

        let motions = MotionCounter()
        DSMotion.$performObserver.withValue(motions.observer) {
            harness.model.expandPending()
        }

        #expect(harness.model.visiblePending.count == 3)
        #expect(motions.count == 1)
    }

    @Test("읽는 책 3권을 모두 편 뒤 \"접기\" → 표지 2개, 움직임 1번")
    func hideAllReadingBooksMovesOnce() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let firstTwo = BookListFixtures.books(from: 1, count: 2)
        let third = Book(id: "bk_3", title: "책 3", author: nil, highlightCount: 3)
        let harness = BookListHarness(
            library: BookListFixtures.library(readingBooks: firstTwo, readingBookTotal: 3),
            booksAPI: FakeBookListAPI(reading: [BookPage(items: firstTwo + [third], nextCursor: nil)]),
            directory: directory.url
        )
        await harness.model.onAppear()
        await harness.model.showAllReadingBooks()
        try #require(harness.model.coverBooks.count == 3)

        let motions = MotionCounter()
        DSMotion.$performObserver.withValue(motions.observer) {
            harness.model.hideAllReadingBooks()
        }

        #expect(harness.model.coverBooks.map(\.id) == ["bk_1", "bk_2"])
        #expect(motions.count == 1)
    }

    @Test("다 읽은 책을 편 뒤 접기 → 펼침 false, 움직임 1번")
    func collapseFinishedBooksMovesOnce() async throws {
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
        await harness.model.expandFinishedBooks()
        try #require(harness.model.isFinishedExpanded == true)

        let motions = MotionCounter()
        DSMotion.$performObserver.withValue(motions.observer) {
            harness.model.collapseFinishedBooks()
        }

        #expect(harness.model.isFinishedExpanded == false)
        #expect(motions.count == 1)
    }
}
