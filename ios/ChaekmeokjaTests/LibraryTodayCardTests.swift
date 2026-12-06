import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct LibraryTodayCardTests {
    private static let secondBook = Library.ReadingBook(id: "bk_2", title: "데미안", highlightCount: 3)

    /// V1이 쓰는 서재: 읽는 책 2권, 최근 문장 1개, 다 읽은 책 1권.
    private static func library(
        pending: [Library.Pending],
        todayReview: Library.TodayReview?
    ) -> Library {
        Library(
            pending: pending,
            pendingTotal: pending.count,
            readingBooks: [LibraryFixtures.readingBook, secondBook],
            readingBookTotal: 2,
            todayReview: todayReview,
            recentHighlights: [LibraryFixtures.recentHighlights[0]],
            finishedBookCount: 1
        )
    }

    /// 빈 서재(읽는 책 0권)에 오늘의 문장만 고른다.
    private static func emptyLibrary(todayReview: Library.TodayReview?) -> Library {
        Library(
            pending: [],
            pendingTotal: 0,
            readingBooks: [],
            readingBookTotal: 0,
            todayReview: todayReview,
            recentHighlights: [],
            finishedBookCount: 0
        )
    }

    @Test("IOS-19 V1 홈 칸 순서: 이어서 하기, 오늘의 문장, 최근 문장. 읽는 책은 위 히어로가 맡는다")
    func sectionOrder() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(
                .success(Self.library(pending: [LibraryFixtures.review], todayReview: LibraryFixtures.todayReview())),
                .success(Self.library(pending: [], todayReview: LibraryFixtures.todayReview())),
                .success(Self.library(pending: [], todayReview: nil))
            ),
            directory: directory.url
        )

        await harness.model.onAppear()

        try #require(harness.model.phase == .loaded)
        #expect(
            harness.model.sections == [.pending, .todayReview, .recentHighlights]
        )

        // pending [] → 오늘의 문장이 첫 칸
        await harness.model.refresh()

        #expect(harness.model.sections.first == .todayReview)
        #expect(harness.model.sections == [.todayReview, .recentHighlights])

        // todayReview null → 오늘의 문장 칸 없음, 최근 문장이 첫 칸
        await harness.model.refresh()

        #expect(!harness.model.sections.contains(.todayReview))
        #expect(harness.model.sections.first == .recentHighlights)
    }

    @Test("IOS-19 V2 읽는 책 없는 홈에 오늘의 문장 → 첫 칸 오늘의 문장. 대조군: 없음 → 오늘의 문장 칸 없음")
    func emptyLibraryKeepsTodayFirst() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(
                .success(Self.emptyLibrary(todayReview: LibraryFixtures.todayReview())),
                .success(Self.emptyLibrary(todayReview: nil))
            ),
            directory: directory.url
        )

        await harness.model.onAppear()

        try #require(harness.model.phase == .loaded)
        #expect(harness.model.sections.first == .todayReview)

        // 대조군: todayReview null
        await harness.model.refresh()

        #expect(!harness.model.sections.contains(.todayReview))
    }

    @Test("IOS-19 V3 오늘의 문장 카드 누름 → reviewCard가 todayReview의 문장과 복습 ID")
    func tappingTodayCardOpensReviewCard() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(defaults: storage.defaults, directory: directory.url)
        await app.model.start()
        try #require(app.model.state == .main)
        let todayReview = LibraryFixtures.todayReview()
        let appModel = app.model
        let library = LibraryModel(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full(pending: [], todayReview: todayReview))),
            cache: LibraryCache(directory: directory.url),
            userID: LibraryFixtures.userA,
            openReviewCard: { highlightId, reviewId in
                appModel.openReviewCard(highlightId: highlightId, reviewId: reviewId)
            },
            store: appModel.dataStore
        )
        await library.onAppear()
        try #require(library.sections.first == .todayReview)
        try #require(app.model.reviewCard == nil)

        library.openTodayReview()

        let card = try #require(app.model.reviewCard)
        #expect(card.highlightId == "hl_9")
        #expect(card.reviewId == "rvw_1")
    }

    @Test("IOS-19 V4 오늘의 문장 카드 제목, 따옴표 문장, 출처 / page null → 책 제목만")
    func todayCardTexts() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(
                .success(LibraryFixtures.full(todayReview: LibraryFixtures.todayReview(page: 132))),
                .success(LibraryFixtures.full(todayReview: LibraryFixtures.todayReview(page: nil)))
            ),
            directory: directory.url
        )

        await harness.model.onAppear()

        let card = try #require(harness.model.todayCard)
        #expect(card.title == "오늘의 문장")
        #expect(card.quotedText == "“작은 습관이 큰 차이를 만든다”")
        #expect(card.source == "[책 제목] 132쪽" || card.source == "[책 제목], 132쪽")
        #expect(card.source == harness.model.todayReviewSourceText)
        #expect(card.accessibilityLabel == "오늘의 문장, 작은 습관이 큰 차이를 만든다")
        #expect(card.accessibilityHint == "오늘의 문장을 열어요")

        // page null
        await harness.model.refresh()

        let noPage = try #require(harness.model.todayCard)
        #expect(noPage.source == "[책 제목]")
        #expect(noPage.quotedText == "“작은 습관이 큰 차이를 만든다”")
    }
}
