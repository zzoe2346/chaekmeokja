import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 홈 히어로: 읽는 책을 옆으로 넘기고, "이 책으로 독서 시작"이 지금 보이는 책으로 세션을 연다.
@Suite
@MainActor
struct HomeHeroTests {
    @Test(
        "읽는 책 3권 → 히어로 첫 권 bk_1, 넘겨 bk_2 → 독서 시작이 bk_2로 세션, 독서 중 화면. 대조군: 넘기지 않으면 bk_1, 모르는 ID로 넘기면 그대로"
    )
    func swipedBookStartsSession() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let library = BookListFixtures.library(
            readingBooks: BookListFixtures.books(from: 1, count: 3), readingBookTotal: 3)
        let harness = BookPickerLibraryHarness(library: library, directory: directory.url)
        await harness.model.onAppear()
        let model = harness.model

        #expect(model.heroBooks.map(\.id) == ["bk_1", "bk_2", "bk_3"])
        #expect(model.heroBook?.id == "bk_1")

        // 대조군: 모르는 ID는 무시한다.
        model.selectHeroBook(id: "bk_x")
        #expect(model.heroBook?.id == "bk_1")

        model.selectHeroBook(id: "bk_2")
        #expect(model.heroBook?.id == "bk_2")
        #expect(model.heroStatsText == model.heroBooks[1].statsText)

        await model.startHeroBook()

        #expect(harness.sessionStartAPI.bookIds == ["bk_2"])
        #expect(harness.presented.routes == [.reading(sessionId: "se_new")])

        // 대조군: 넘기지 않은 홈은 첫 권으로 연다.
        let controlDirectory = TestDirectory()
        defer { controlDirectory.tearDown() }
        let control = BookPickerLibraryHarness(library: library, directory: controlDirectory.url)
        await control.model.onAppear()
        await control.model.startHeroBook()
        #expect(control.sessionStartAPI.bookIds == ["bk_1"])
    }

    @Test("넘겨 고른 책이 다시 받은 서재에서 빠짐 → 히어로가 첫 권으로. 대조군: 남아 있으면 그대로")
    func selectionFallsBackWhenBookLeaves() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let three = BookListFixtures.books(from: 1, count: 3)
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(
                .success(BookListFixtures.library(readingBooks: three, readingBookTotal: 3)),
                .success(BookListFixtures.library(readingBooks: three, readingBookTotal: 3)),
                .success(BookListFixtures.library(readingBooks: Array(three.prefix(2)), readingBookTotal: 2))
            ),
            directory: directory.url
        )
        await harness.model.onAppear()
        harness.model.selectHeroBook(id: "bk_3")

        // 대조군
        await harness.model.refresh()
        #expect(harness.model.heroBook?.id == "bk_3")

        await harness.model.refresh()
        #expect(harness.model.heroBook?.id == "bk_1")
    }
}
