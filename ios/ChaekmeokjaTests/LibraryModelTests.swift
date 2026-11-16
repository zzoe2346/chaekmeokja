import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct LibraryModelTests {
    @Test(
        "LIB-01 V19 pending 3개(pendingTotal 3), readingBooks 1권, todayReview, recentHighlights 2개, finishedBookCount 4 → 이어서 하기 2줄과 \"1개 더 보기\", 펼치면 3줄. 읽는 책 1장, 복습 문장, 최근 문장 2줄, \"다 읽은 책 4권\". 대조군: pending [], todayReview null, recentHighlights [], finishedBookCount 0 → 네 칸 모두 없음"
    )
    func drawsEverySectionAndHidesEmptyOnes() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
            directory: directory.url
        )

        await harness.model.onAppear()

        let model = harness.model
        #expect(model.phase == .loaded)
        #expect(model.visiblePending.map(\.sessionId) == ["ses_3", "ses_2"])
        #expect(model.morePendingText == "1개 더 보기")
        model.expandPending()
        #expect(model.visiblePending.map(\.sessionId) == ["ses_3", "ses_2", "ses_1"])
        #expect(model.readingBooks.count == 1)
        #expect(model.todayReview != nil)
        #expect(model.recentHighlights.count == 2)
        #expect(model.finishedBooksText == "다 읽은 책 4권")
        #expect(!model.isEmptyLibrary)

        // 대조군: 네 칸이 모두 빔
        let emptyDirectory = TestDirectory()
        defer { emptyDirectory.tearDown() }
        let empty = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.empty())),
            directory: emptyDirectory.url
        )

        await empty.model.onAppear()

        #expect(empty.model.phase == .loaded)
        #expect(empty.model.visiblePending.isEmpty)
        #expect(empty.model.morePendingText == nil)
        #expect(empty.model.todayReview == nil)
        #expect(empty.model.recentHighlights.isEmpty)
        #expect(empty.model.finishedBooksText == nil)
        #expect(empty.model.readingBooks.count == 1)
    }

    @Test(
        "LIB-01 V20 pending review remainingPhotoCount 1 → 칩 \"1장 남음\" / action suggestionCount 3 → 칩 \"제안 3개\". todayReview.highlight.page 132 → 출처 \"[책 제목] 132쪽\" / page null → \"[책 제목]\""
    )
    func chipAndSourceTexts() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(
                .success(LibraryFixtures.full(pending: [LibraryFixtures.review, LibraryFixtures.action])),
                .success(LibraryFixtures.full(todayReview: LibraryFixtures.todayReview(page: nil)))
            ),
            directory: directory.url
        )

        await harness.model.onAppear()

        #expect(harness.model.chipText(for: LibraryFixtures.review) == "1장 남음")
        #expect(harness.model.chipText(for: LibraryFixtures.action) == "제안 3개")
        #expect(
            harness.model.todayReviewSourceText == "[책 제목] 132쪽"
                || harness.model.todayReviewSourceText == "[책 제목], 132쪽")

        // 쪽수 없음
        await harness.model.refresh()

        #expect(harness.model.todayReviewSourceText == "[책 제목]")
    }

    @Test(
        "LIB-01 V22 readingBookTotal 0 → 빈 서재. 대조군: readingBookTotal 0, finishedBookCount 2 → 빈 서재와 \"다 읽은 책 2권\"이 함께"
    )
    func emptyLibraryKeepsOtherSections() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(
                .success(LibraryFixtures.empty(readingBookTotal: 0)),
                .success(LibraryFixtures.empty(readingBookTotal: 0, finishedBookCount: 2))
            ),
            directory: directory.url
        )

        await harness.model.onAppear()

        #expect(harness.model.phase == .loaded)
        #expect(harness.model.isEmptyLibrary)
        #expect(harness.model.finishedBooksText == nil)

        // 대조군: 다 읽은 책이 있음
        await harness.model.refresh()

        #expect(harness.model.isEmptyLibrary)
        #expect(harness.model.finishedBooksText == "다 읽은 책 2권")
    }

    @Test(
        "LIB-01 V25 GET /library 연결 실패, 캐시 있음 → 캐시 내용과 연결 없음 띠, 독서 시작 꺼짐 / 캐시 없음 → 불러오지 못함 / 500 → 불러오지 못함. 다시 해 보기에 200 → 내용, 띠 없음"
    )
    func offlineShowsCacheOtherwiseFails() async throws {
        // 연결 실패, 캐시 있음
        let cachedDirectory = TestDirectory()
        defer { cachedDirectory.tearDown() }
        let cached = LibraryFixtures.full()
        LibraryCache(directory: cachedDirectory.url).save(cached, userID: LibraryFixtures.userA)
        let offline = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.failure(LibraryFixtures.offline)),
            directory: cachedDirectory.url
        )

        await offline.model.onAppear()

        #expect(offline.model.phase == .loaded)
        #expect(offline.model.library == cached)
        #expect(offline.model.isOffline)
        #expect(offline.model.offlineBanner == "인터넷에 연결되어 있지 않아요. 마지막으로 불러온 내용을 보여 드려요")
        #expect(!offline.model.canStartReading)
        #expect(offline.model.startReadingHint == "연결되면 독서를 시작할 수 있어요")

        // 연결 실패, 캐시 없음
        let noCacheDirectory = TestDirectory()
        defer { noCacheDirectory.tearDown() }
        let noCache = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.failure(LibraryFixtures.offline)),
            directory: noCacheDirectory.url
        )

        await noCache.model.onAppear()

        #expect(noCache.model.phase == .failed)
        #expect(noCache.model.library == nil)

        // 500, 이어서 다시 해 보기에 200
        let serverDirectory = TestDirectory()
        defer { serverDirectory.tearDown() }
        let fresh = LibraryFixtures.full(finishedBookCount: 7)
        let server = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.failure(LibraryFixtures.serverError), .success(fresh)),
            directory: serverDirectory.url
        )

        await server.model.onAppear()

        #expect(server.model.phase == .failed)
        #expect(server.model.library == nil)

        await server.model.retry()

        #expect(server.libraryAPI.callCount == 2)
        #expect(server.model.phase == .loaded)
        #expect(server.model.library == fresh)
        #expect(!server.model.isOffline)
        #expect(server.model.offlineBanner == nil)
        #expect(server.model.canStartReading)
    }

    @Test("LIB-01 V27 응답 전 → 불러오는 중 상태. 200 뒤 → 불러오는 중 아님")
    func loadingUntilResponse() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(holdFirst: true, .success(LibraryFixtures.full())),
            directory: directory.url
        )

        let appear = Task { await harness.model.onAppear() }
        await harness.waitForFirstCall()
        try #require(harness.libraryAPI.callCount == 1)

        #expect(harness.model.phase == .loading)

        harness.libraryAPI.release()
        await appear.value

        #expect(harness.model.phase != .loading)
        #expect(harness.model.phase == .loaded)
    }

    @Test(
        "LIB-01 V35 서재가 처음 보임 → GET /library 1번 / 당겨서 새로 고침 → 1번 더 / 앱이 앞으로 옴(scenePhase active) → 1번 더. 대조군: 다른 탭에 갔다가 서재 탭으로 돌아옴 → 더 부르지 않음"
    )
    func reloadsOnAppearRefreshAndActive() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
            directory: directory.url
        )

        await harness.model.onAppear()
        #expect(harness.libraryAPI.callCount == 1)

        await harness.model.refresh()
        #expect(harness.libraryAPI.callCount == 2)

        await harness.model.sceneBecameActive()
        #expect(harness.libraryAPI.callCount == 3)

        // 대조군: 다른 탭에 갔다가 돌아와 서재가 다시 보임
        await harness.model.onAppear()
        #expect(harness.libraryAPI.callCount == 3)
    }
}
