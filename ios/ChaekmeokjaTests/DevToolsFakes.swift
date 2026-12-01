import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 개발 도구 시트(SEO-250) 테스트가 쓰는 가짜와 도우미.

/// 로그인·로그아웃 가짜. 부른 순서를 `events`에 남긴다("logout", "dev:<이름>", "apple").
///
/// - 개발 로그인이 성공하면 `APIService`처럼 토큰 저장소에 토큰을 둔다. 로그아웃은 토큰을 지운다.
/// - `devLoginError`가 있으면 개발 로그인은 그것으로 실패하고 토큰을 두지 않는다.
final class DevToolsFakeAuthAPI: AuthAPI, Sendable {
    static let devTokens = Tokens(accessToken: "access-devtools-222", refreshToken: "refresh-devtools-222")

    private let recorded = Mutex<[String]>([])
    private let tokenStore: any TokenStore
    private let devLoginError: APIError?

    init(tokenStore: any TokenStore, devLoginError: APIError? = nil) {
        self.tokenStore = tokenStore
        self.devLoginError = devLoginError
    }

    /// 받은 호출, 받은 순서대로.
    var events: [String] {
        recorded.withLock { $0 }
    }

    func login(apple credential: AppleCredential) async throws {
        recorded.withLock { $0.append("apple") }
        tokenStore.save(SignInFixtures.tokens)
    }

    func login(dev name: String) async throws {
        recorded.withLock { $0.append("dev:" + name) }
        if let devLoginError { throw devLoginError }
        tokenStore.save(Self.devTokens)
    }

    func logout() async {
        recorded.withLock { $0.append("logout") }
        tokenStore.clear()
    }
}

/// `GET /highlights` 한 번의 입력.
struct DevToolsListCall: Sendable, Equatable {
    let bookId: String?
    let query: String?
    let cursor: String?
    let limit: Int?
}

/// 문장 목록과 감상 서버 가짜. `GET /highlights`(커서)와 `PUT /highlights/{id}/feeling`을 한 서버 상태로 답한다.
///
/// - 문장은 넣은 순서(최근 것 먼저)로 돌려준다. 한 쪽은 `limit`개, nil이면 서버 기본 `maxPageSize`개.
///   실제 서버처럼 한 쪽은 `maxPageSize`개를 넘지 않는다(더 큰 `limit`은 줄인다).
/// - 커서는 다음 쪽의 시작 위치 글자("c10"). 마지막 쪽이면 nil.
/// - `PUT`은 세 칸으로 감상을 덮어쓰고, 세 칸이 모두 비면 지운다.
/// - `failList(call:)`·`failFeeling(call:)`로 정한 번호(1부터)의 호출은 서버 상태를 바꾸지 않고 실패한다.
/// - `gate`를 주면 `PUT`마다 호출을 남긴 뒤 문이 열릴 때까지 붙잡는다.
final class DevToolsFakeHighlightServer: HighlightsAPI, HighlightFeelingAPI, Sendable {
    static let maxPageSize = 20

    private struct State {
        var highlights: [Highlight]
        var feelings: [String: HighlightFeeling] = [:]
        var listCalls: [DevToolsListCall] = []
        var feelingCalls: [FeelingCall] = []
        var listFailures: [Int: APIError] = [:]
        var feelingFailures: [Int: APIError] = [:]
    }

    private let state: Mutex<State>
    private let gate: UploadGate?

    init(count: Int, gate: UploadGate? = nil) {
        self.gate = gate
        self.state = Mutex(State(highlights: DevToolsFixtures.highlights(count: count)))
    }

    // MARK: 정하기

    /// `number`번째 `GET /highlights`를 `error`로 실패시킨다.
    func failList(call number: Int, _ error: APIError) {
        state.withLock { $0.listFailures[number] = error }
    }

    /// `number`번째 `PUT`을 `error`로 실패시킨다. 서버 상태는 그대로.
    func failFeeling(call number: Int, _ error: APIError) {
        state.withLock { $0.feelingFailures[number] = error }
    }

    /// 모든 문장에 감상이 있는 것처럼 둔다.
    func seedFeelingsOnAll() {
        state.withLock { state in
            for highlight in state.highlights {
                state.feelings[highlight.id] = FeelingFixtures.feeling(rating: 4, emotions: [.insight], memo: "전에 쓴 감상")
            }
        }
    }

    // MARK: 받은 호출

    var listCalls: [DevToolsListCall] { state.withLock { $0.listCalls } }
    var feelingCalls: [FeelingCall] { state.withLock { $0.feelingCalls } }
    var allIds: [String] { state.withLock { $0.highlights.map(\.id) } }

    /// 지금 서버에 있는 감상.
    func serverFeeling(id: String) -> HighlightFeeling? {
        state.withLock { $0.feelings[id] }
    }

    // MARK: API

    func list(bookId: String?, query: String?, cursor: String?) async throws -> HighlightPage {
        try await list(bookId: bookId, query: query, cursor: cursor, limit: nil)
    }

    func list(bookId: String?, query: String?, cursor: String?, limit: Int?) async throws -> HighlightPage {
        let result: Result<HighlightPage, APIError> = state.withLock { state in
            state.listCalls.append(DevToolsListCall(bookId: bookId, query: query, cursor: cursor, limit: limit))
            if let error = state.listFailures[state.listCalls.count] { return .failure(error) }
            let start = cursor.flatMap { Int($0.dropFirst()) } ?? 0
            let size = min(limit ?? Self.maxPageSize, Self.maxPageSize)
            let end = min(start + size, state.highlights.count)
            let items = start < end ? Array(state.highlights[start..<end]) : []
            let next = end < state.highlights.count ? "c\(end)" : nil
            return .success(HighlightPage(items: items, nextCursor: next))
        }
        return try result.get()
    }

    func saveFeeling(id: String, rating: Int?, emotions: [FeelingEmotion], memo: String) async throws
        -> HighlightDetail
    {
        let result: Result<HighlightDetail, APIError> = state.withLock { state in
            state.feelingCalls.append(FeelingCall(id: id, rating: rating, emotions: emotions, memo: memo))
            if let error = state.feelingFailures[state.feelingCalls.count] { return .failure(error) }
            guard let highlight = state.highlights.first(where: { $0.id == id }) else {
                return .failure(FeelingFixtures.notFound)
            }
            let isEmpty = rating == nil && emotions.isEmpty && memo.isEmpty
            let feeling = isEmpty ? nil : FeelingFixtures.feeling(rating: rating, emotions: emotions, memo: memo)
            state.feelings[id] = feeling
            return .success(
                HighlightDetail(
                    id: highlight.id, text: highlight.text, page: highlight.page, savedAt: highlight.savedAt,
                    book: highlight.book, photoId: nil, actions: [], feeling: feeling))
        }
        if let gate {
            await gate.wait()
        }
        return try result.get()
    }
}

enum DevToolsFixtures {
    static let offline = APIError.network(.notConnectedToInternet)
    static let serverError = APIError.server(status: 500, code: "INTERNAL", message: "잠시 뒤에 다시 해 주세요")
    static let devLoginOff = APIError.server(status: 404, code: "NOT_FOUND", message: "찾을 수 없어요")

    /// 최근 것 먼저. ID는 "hl_01"부터.
    static func highlights(count: Int) -> [Highlight] {
        let newest = MySentencesFixtures.date("2026-11-30T12:00:00Z")
        return (0..<count).map { index in
            Highlight(
                id: String(format: "hl_%02d", index + 1),
                text: "문장 \(index + 1)",
                page: index + 1,
                savedAt: newest.addingTimeInterval(-Double(index) * 60),
                book: HighlightBookLabel(id: "bk_1", title: "책 하나")
            )
        }
    }
}

/// 개발 도구가 부른 카탈로그 열기 수.
@MainActor
final class DevToolsCatalogOpener {
    private(set) var count = 0

    func open() {
        count += 1
    }
}

/// 개발 도구 가짜를 모두 붙인 `AppModel`과 `DevToolsModel` 하나.
/// 사용자 `LibraryFixtures.userA`로, 토큰을 가진 채 시작한다. 끝나면 `tearDown()`을 부른다.
@MainActor
struct DevToolsHarness {
    let appModel: AppModel
    let tools: DevToolsModel
    let authAPI: DevToolsFakeAuthAPI
    let server: DevToolsFakeHighlightServer
    let tokenStore: InMemoryTokenStore
    let catalog: DevToolsCatalogOpener
    let storage: TestDefaults

    init(
        highlightCount: Int = 20,
        devLoginError: APIError? = nil,
        gate: UploadGate? = nil,
        storage: TestDefaults = TestDefaults()
    ) {
        let defaults = storage.defaults
        let tokenStore = InMemoryTokenStore(tokens: LaunchFixtures.tokens)
        let authAPI = DevToolsFakeAuthAPI(tokenStore: tokenStore, devLoginError: devLoginError)
        let server = DevToolsFakeHighlightServer(count: highlightCount, gate: gate)
        let catalog = DevToolsCatalogOpener()
        let appModel = AppModel(
            appVersion: "1.0.0",
            tokenStore: tokenStore,
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config())),
            meAPI: FakeMeAPI(
                .success(Me(id: LibraryFixtures.userA, agreements: LaunchFixtures.currentAgreements))
            ),
            configStore: AppConfigStore(defaults: defaults),
            urlOpener: FakeURLOpener(),
            highlightsAPI: server,
            highlightFeelingAPI: server,
            authAPI: authAPI,
            appleSignIn: AppleSignIn(authorizer: FakeAppleAuthorizer(.success(SignInFixtures.authorization))),
            deviceIdentity: DeviceIdentity(defaults: defaults)
        )
        self.storage = storage
        self.tokenStore = tokenStore
        self.authAPI = authAPI
        self.server = server
        self.catalog = catalog
        self.appModel = appModel
        self.tools = DevToolsModel(
            appModel: appModel,
            dataStore: appModel.dataStore,
            defaults: defaults,
            openCatalog: { catalog.open() }
        )
    }

    var defaults: UserDefaults {
        storage.defaults
    }

    func tearDown() {
        storage.tearDown()
    }
}
