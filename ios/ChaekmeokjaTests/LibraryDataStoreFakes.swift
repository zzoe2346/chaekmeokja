import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 서재를 `DataStore`로 읽는 테스트(SEO-173)가 쓰는 가짜와 도우미.

/// `GET /library` 가짜. 부르면 `release()`까지 돌아오지 않는다. 닿은 것은 `arrival()`로 기다린다.
final class HeldLibraryAPI: LibraryAPI, Sendable {
    private struct State {
        var callCount = 0
        var released = false
        var held: CheckedContinuation<Void, Never>?
        var arrivalWaiter: CheckedContinuation<Void, Never>?
    }

    private let state = Mutex(State())
    private let result: Result<Library, APIError>

    init(_ result: Result<Library, APIError>) {
        self.result = result
    }

    var callCount: Int {
        state.withLock { $0.callCount }
    }

    /// 첫 호출이 가짜에 닿을 때까지 기다린다. 오지 않으면 끝나지 않으니 테스트에 `.timeLimit`를 둔다.
    func arrival() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let arrived = state.withLock { state in
                if state.callCount > 0 { return true }
                state.arrivalWaiter = continuation
                return false
            }
            if arrived { continuation.resume() }
        }
    }

    /// 멈춘 호출을 끝낸다.
    func release() {
        let held = state.withLock { state in
            state.released = true
            let held = state.held
            state.held = nil
            return held
        }
        held?.resume()
    }

    func library() async throws -> Library {
        let waiter = state.withLock { state in
            state.callCount += 1
            let waiter = state.arrivalWaiter
            state.arrivalWaiter = nil
            return waiter
        }
        waiter?.resume()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let resumeNow = state.withLock { state in
                if state.released { return true }
                state.held = continuation
                return false
            }
            if resumeNow { continuation.resume() }
        }
        return try result.get()
    }
}

enum LibraryStoreFixtures {
    /// 파일에 둔 옛 서재. `LibraryFixtures.full()`과 같다(bk_1 "아주 작은 습관의 힘", 최근 hl_9·hl_8, 오늘의 문장 hl_9).
    static let cached = LibraryFixtures.full()

    /// 연결이 돌아온 뒤 서버가 준 서재. 책 제목, 최근 문장, 오늘의 문장, 수가 파일과 다르다.
    static let fresh = Library(
        pending: [],
        pendingTotal: 0,
        readingBooks: [Library.ReadingBook(id: "bk_1", title: "서버 새 제목", highlightCount: 13)],
        readingBookTotal: 1,
        todayReview: Library.TodayReview(
            reviewId: "rvw_2",
            highlight: Library.ReviewHighlight(
                id: "hl_7",
                text: "서버 오늘 문장",
                bookTitle: "서버 새 제목",
                page: 5,
                savedAt: LibraryFixtures.date("2026-11-06T03:00:00Z")
            )
        ),
        recentHighlights: [
            Library.RecentHighlight(id: "hl_9", text: "서버 새 글"),
            Library.RecentHighlight(id: "hl_7", text: "서버 오늘 문장"),
        ],
        finishedBookCount: 7
    )

    /// `LibraryFixtures.full()`에서 책과 문장 값만 바꾼 서재. ID와 서재에만 있는 칸은 같다.
    static let changedRows = Library(
        pending: LibraryFixtures.full().pending,
        pendingTotal: LibraryFixtures.full().pendingTotal,
        readingBooks: [Library.ReadingBook(id: "bk_1", title: "서재 새 제목", highlightCount: 20)],
        readingBookTotal: 1,
        todayReview: Library.TodayReview(
            reviewId: "rvw_1",
            highlight: Library.ReviewHighlight(
                id: "hl_9",
                text: "서재 새 글",
                bookTitle: "[책 제목]",
                page: 132,
                savedAt: LibraryFixtures.date("2026-11-05T03:00:00Z")
            )
        ),
        recentHighlights: [
            Library.RecentHighlight(id: "hl_9", text: "서재 새 글"),
            Library.RecentHighlight(id: "hl_8", text: "새는 알에서 나오려고 투쟁한다"),
        ],
        finishedBookCount: 4
    )

    /// hl_8을 지운 뒤 서버가 다시 센 서재. bk_1 문장 수 11, 최근 문장 hl_9 하나.
    static let afterDelete = Library(
        pending: [],
        pendingTotal: 0,
        readingBooks: [Library.ReadingBook(id: "bk_1", title: "아주 작은 습관의 힘", highlightCount: 11)],
        readingBookTotal: 1,
        todayReview: LibraryFixtures.todayReview(),
        recentHighlights: [Library.RecentHighlight(id: "hl_9", text: "작은 습관이 큰 차이를 만든다")],
        finishedBookCount: 4
    )

    /// 받은 `store`를 읽는 서재 화면 모델. 가이드 기록은 따로 만든 `defaults`에 둔다.
    @MainActor
    static func model(
        store: DataStore,
        libraryAPI: any LibraryAPI,
        cache: LibraryCache,
        defaults: TestDefaults,
        userID: String = LibraryFixtures.userA,
        isSignedIn: @escaping @MainActor () -> Bool = { true }
    ) -> LibraryModel {
        LibraryModel(
            libraryAPI: libraryAPI,
            cache: cache,
            userID: userID,
            isSignedIn: isSignedIn,
            bookAddAPI: NoBookAddAPI(),
            bookTitleMaxLength: nil,
            bookAuthorMaxLength: nil,
            openReviewCard: { _, _ in },
            sessionStartAPI: NoSessionStartAPI(),
            presentSession: { _ in },
            isCovered: { false },
            guideStore: GuideStore(defaults: defaults.defaults),
            store: store
        )
    }
}

/// `GET /me`가 처음에는 `userA`, 다음부터 `userB`를 주는 `AppModel`. 서재 캐시는 임시 폴더.
/// 강제 종료 등으로 로그아웃 정리 없이 다른 사용자가 들어오는 길. 끝나면 `tearDown()`을 부른다.
@MainActor
struct LibraryUserSwitchHarness {
    let model: AppModel
    let storage: TestDefaults
    let cacheDirectory: TestDirectory

    init() {
        let storage = TestDefaults()
        let cacheDirectory = TestDirectory()
        self.storage = storage
        self.cacheDirectory = cacheDirectory
        self.model = AppModel(
            appVersion: "1.0.0",
            tokenStore: InMemoryTokenStore(tokens: LaunchFixtures.tokens),
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config())),
            meAPI: FakeMeAPI(
                .success(Me(id: LibraryFixtures.userA, agreements: LaunchFixtures.currentAgreements)),
                .success(Me(id: LibraryFixtures.userB, agreements: LaunchFixtures.currentAgreements))
            ),
            configStore: AppConfigStore(defaults: storage.defaults),
            urlOpener: FakeURLOpener(),
            libraryCache: LibraryCache(directory: cacheDirectory.url)
        )
    }

    func tearDown() {
        storage.tearDown()
        cacheDirectory.tearDown()
    }
}
