import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 복습 카드 테스트가 쓰는 가짜와 도우미.

/// `GET /highlights/{id}`·`/similar` 가짜. 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 `id`를 남긴다.
final class ReviewCardDetailAPI: HighlightDetailAPI, Sendable {
    private struct State {
        var detailResults: [Result<HighlightDetail, APIError>]
        var similarResults: [Result<[SimilarHighlight], APIError>]
        var detailIDs: [String] = []
        var similarIDs: [String] = []
    }

    private let state: Mutex<State>

    init(
        detail: [Result<HighlightDetail, APIError>] = [.success(ReviewCardFixtures.detail())],
        similar: [Result<[SimilarHighlight], APIError>] = [.success([])]
    ) {
        self.state = Mutex(State(detailResults: detail, similarResults: similar))
    }

    /// `detail`이 받은 `id`, 받은 순서대로.
    var detailIDs: [String] {
        state.withLock { $0.detailIDs }
    }

    /// `similar`가 받은 `id`, 받은 순서대로.
    var similarIDs: [String] {
        state.withLock { $0.similarIDs }
    }

    func detail(id: String) async throws -> HighlightDetail {
        let result = state.withLock { state in
            state.detailIDs.append(id)
            return state.detailResults.count > 1 ? state.detailResults.removeFirst() : state.detailResults[0]
        }
        return try result.get()
    }

    func similar(id: String) async throws -> [SimilarHighlight] {
        let result = state.withLock { state in
            state.similarIDs.append(id)
            return state.similarResults.count > 1 ? state.similarResults.removeFirst() : state.similarResults[0]
        }
        return try result.get()
    }
}

enum ReviewCardFixtures {
    static let book = HighlightBookLabel(id: "bk_A", title: "[책 제목]")

    static func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    /// 2026-11-05 10:00(Asia/Seoul)에 남긴 문장.
    static func detail(
        id: String = "hl_1",
        text: String = "작은 습관이 큰 차이를 만든다",
        page: Int? = 132,
        savedAt: Date = date("2026-11-05T10:00:00+09:00"),
        book: HighlightBookLabel? = book
    ) -> HighlightDetail {
        HighlightDetail(
            id: id,
            text: text,
            page: page,
            savedAt: savedAt,
            book: book,
            photoId: "ph_1"
        )
    }
}

/// 복습 카드 가짜를 넘긴 `AppModel` 하나. `GET /me`는 `userA`, 지금 약관 버전을 준다.
///
/// 로그인 가짜는 성공하면 토큰 저장소에 토큰을 둔다. 서재 캐시는 임시 폴더에 둔다.
@MainActor
struct ReviewCardAppHarness {
    let model: AppModel
    let detailAPI: ReviewCardDetailAPI
    let tokenStore: InMemoryTokenStore

    init(
        tokens: Tokens? = LaunchFixtures.tokens,
        detailAPI: ReviewCardDetailAPI = ReviewCardDetailAPI(),
        defaults: UserDefaults,
        directory: URL
    ) {
        let tokenStore = InMemoryTokenStore(tokens: tokens)
        self.tokenStore = tokenStore
        self.detailAPI = detailAPI
        self.model = AppModel(
            appVersion: "1.0.0",
            tokenStore: tokenStore,
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config())),
            meAPI: FakeMeAPI(
                .success(Me(id: LibraryFixtures.userA, agreements: LaunchFixtures.currentAgreements))
            ),
            configStore: AppConfigStore(defaults: defaults),
            urlOpener: FakeURLOpener(),
            libraryCache: LibraryCache(directory: directory),
            highlightDetailAPI: detailAPI,
            authAPI: FakeAuthAPI(tokenStore: tokenStore),
            appleSignIn: AppleSignIn(authorizer: FakeAppleAuthorizer(.success(SignInFixtures.authorization)))
        )
    }
}

/// 화면 모델이 띄운 일이 끝나기를 기다린다.
@MainActor
enum ReviewCardWait {
    /// 조건이 맞을 때까지(최대 1000번 양보) 기다린다.
    static func until(_ condition: () -> Bool) async {
        var tries = 0
        while !condition(), tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }

    /// 띄웠을지 모르는 일이 돌 틈을 준다. "부르지 않음"을 보기 전에 쓴다.
    static func settle() async {
        for _ in 0..<200 {
            await Task.yield()
        }
    }

    /// 앱 모델에 카드가 뜰 때까지 기다린다. 본문은 화면의 문장 상세가 받는다.
    static func cardLoaded(_ model: AppModel) async {
        await until { model.reviewCard != nil }
    }
}
