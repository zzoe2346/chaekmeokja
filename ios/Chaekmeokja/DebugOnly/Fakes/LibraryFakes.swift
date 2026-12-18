import APIClient
import Foundation
import Synchronization

/// 서재 테스트가 쓰는 가짜와 도우미.

/// `GET /library` 가짜. 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 부른 수를 센다.
///
/// `holdFirst`면 첫 호출은 `release()`를 부를 때까지 끝나지 않는다.
final class FakeLibraryAPI: LibraryAPI, Sendable {
    private struct State {
        var results: [Result<Library, APIError>]
        var callCount = 0
        var released = false
        var held: CheckedContinuation<Void, Never>?
    }

    private let state: Mutex<State>
    private let holdFirst: Bool

    init(holdFirst: Bool = false, _ results: Result<Library, APIError>...) {
        self.holdFirst = holdFirst
        self.state = Mutex(State(results: results))
    }

    var callCount: Int {
        state.withLock { $0.callCount }
    }

    /// 멈춰 둔 첫 호출을 끝낸다.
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
        let (isFirst, result) = state.withLock { state in
            state.callCount += 1
            let result = state.results.count > 1 ? state.results.removeFirst() : state.results[0]
            return (state.callCount == 1, result)
        }
        if holdFirst, isFirst {
            await withCheckedContinuation { continuation in
                let resumeNow = state.withLock { state in
                    if state.released { return true }
                    state.held = continuation
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        }
        return try result.get()
    }
}

/// 테스트마다 따로 쓰는 임시 폴더. 끝나면 `tearDown()`으로 지운다. 폴더는 만들지 않는다.
struct TestDirectory {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("library-cache-\(UUID().uuidString)", isDirectory: true)

    func tearDown() {
        try? FileManager.default.removeItem(at: url)
    }

    /// 파일 보호 등급을 `attributesOfItem` 모양으로 읽는다.
    ///
    /// 시뮬레이터의 `attributesOfItem`은 `.protectionKey`를 비워 주므로 `URLResourceValues`로 읽는다.
    static func protectionAttributes(of url: URL) throws -> [FileAttributeKey: Any] {
        let mapping: [URLFileProtection: FileProtectionType] = [
            .none: .none,
            .complete: .complete,
            .completeUnlessOpen: .completeUnlessOpen,
            .completeUntilFirstUserAuthentication: .completeUntilFirstUserAuthentication,
        ]
        guard let protection = try url.resourceValues(forKeys: [.fileProtectionKey]).fileProtection,
            let type = mapping[protection]
        else { return [:] }
        return [.protectionKey: type]
    }
}

enum LibraryFixtures {
    static let userA = "usr_A111"
    static let userB = "usr_B222"
    static let offline = APIError.network(.notConnectedToInternet)
    static let serverError = APIError.server(status: 500, code: "INTERNAL", message: "잠시 뒤에 다시 해 주세요")

    static func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    static let review = Library.Pending(
        sessionId: "ses_3",
        kind: .review,
        bookTitle: "아주 작은 습관의 힘",
        endedAt: date("2026-11-08T00:30:00Z"),
        remainingPhotoCount: 1
    )

    /// 두 번째로 최근 대기. 사진을 다 보지 않은 되짚어 보기.
    static let middleReview = Library.Pending(
        sessionId: "ses_2",
        kind: .review,
        bookTitle: "데미안",
        endedAt: date("2026-11-07T12:00:00Z"),
        remainingPhotoCount: 3
    )

    static let olderReview = Library.Pending(
        sessionId: "ses_1",
        kind: .review,
        bookTitle: "데미안",
        endedAt: date("2026-11-01T12:00:00Z"),
        remainingPhotoCount: 2
    )

    static let readingBook = Library.ReadingBook(
        id: "bk_1", title: PromoFixtures.isOn ? PromoFixtures.bookTitle : "아주 작은 습관의 힘", highlightCount: 12)

    static func todayReview(page: Int? = 132) -> Library.TodayReview {
        Library.TodayReview(
            reviewId: "rvw_1",
            highlight: Library.ReviewHighlight(
                id: "hl_9",
                text: "작은 습관이 큰 차이를 만든다",
                bookTitle: "[책 제목]",
                page: page,
                savedAt: date("2026-11-05T03:00:00Z")
            )
        )
    }

    static let recentHighlights = [
        Library.RecentHighlight(id: "hl_9", text: "작은 습관이 큰 차이를 만든다"),
        Library.RecentHighlight(id: "hl_8", text: "새는 알에서 나오려고 투쟁한다"),
    ]

    /// 모든 칸이 찬 서재. `pending`은 최근 것부터.
    static func full(
        pending: [Library.Pending] = [review, middleReview, olderReview],
        todayReview: Library.TodayReview? = todayReview(),
        finishedBookCount: Int = 4
    ) -> Library {
        Library(
            pending: pending,
            pendingTotal: pending.count,
            readingBooks: [readingBook],
            readingBookTotal: 1,
            todayReview: todayReview,
            recentHighlights: recentHighlights,
            finishedBookCount: finishedBookCount
        )
    }

    /// 빈 칸만 있는 서재.
    static func empty(readingBookTotal: Int = 1, finishedBookCount: Int = 0) -> Library {
        Library(
            pending: [],
            pendingTotal: 0,
            readingBooks: readingBookTotal == 0 ? [] : [readingBook],
            readingBookTotal: readingBookTotal,
            todayReview: nil,
            recentHighlights: [],
            finishedBookCount: finishedBookCount
        )
    }
}

/// 서재 화면 모델 하나와 그 가짜. 캐시는 임시 폴더에 둔다.
@MainActor
struct LibraryHarness {
    let model: LibraryModel
    let libraryAPI: FakeLibraryAPI
    let cache: LibraryCache

    init(libraryAPI: FakeLibraryAPI, directory: URL, userID: String = LibraryFixtures.userA) {
        self.libraryAPI = libraryAPI
        self.cache = LibraryCache(directory: directory)
        self.model = LibraryModel(libraryAPI: libraryAPI, cache: cache, userID: userID, store: DataStore())
    }

    /// 첫 `GET /library`가 가짜에 닿을 때까지 기다린다.
    func waitForFirstCall() async {
        var tries = 0
        while libraryAPI.callCount == 0, tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }
}

/// 서재 캐시를 임시 폴더에 둔 `AppModel` 하나. `GET /me`는 `userA`, 지금 약관 버전을 준다.
@MainActor
struct SignedInLibraryHarness {
    let model: AppModel
    let configStore: AppConfigStore
    let cache: LibraryCache
    let tokenStore: InMemoryTokenStore

    init(tokens: Tokens? = LaunchFixtures.tokens, defaults: UserDefaults, directory: URL) {
        let tokenStore = InMemoryTokenStore(tokens: tokens)
        self.tokenStore = tokenStore
        self.configStore = AppConfigStore(defaults: defaults)
        self.cache = LibraryCache(directory: directory)
        self.model = AppModel(
            appVersion: "1.0.0",
            tokenStore: tokenStore,
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config())),
            meAPI: FakeMeAPI(
                .success(Me(id: LibraryFixtures.userA, agreements: LaunchFixtures.currentAgreements))
            ),
            configStore: configStore,
            urlOpener: FakeURLOpener(),
            libraryCache: cache
        )
    }
}
