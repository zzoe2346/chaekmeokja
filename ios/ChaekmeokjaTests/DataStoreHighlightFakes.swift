import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// `DataStore` 테스트가 쓰는 가짜와 도우미(SEO-157).

/// 문장 서버 가짜. `GET /highlights`, `GET /highlights/{id}`, `PATCH`, `DELETE`를 한 서버 상태로 답한다.
///
/// - 응답은 요청이 닿은 때의 서버 상태로 만든다. 멈춘 요청은 풀린 뒤에도 그때의 값(옛 값)을 돌려준다.
/// - `script…`로 넣은 결과가 있으면 서버 상태 대신 그것을 차례로 돌려준다.
/// - 종류마다 호출에 1부터 번호를 매기고, `hold`로 정한 번호는 `release`까지 끝나지 않는다.
/// - `arrival`은 그 종류의 호출이 그 수만큼 닿으면 돌아온다(시계로 기다리지 않는다).
final class StoreFakeHighlightServer: HighlightsAPI, HighlightDetailAPI, HighlightEditAPI, Sendable {
    enum Kind: Sendable, Hashable {
        case list
        case detail
        case edit
        case delete
    }

    struct EditCall: Sendable, Equatable {
        let id: String
        let text: String
        let method: HighlightEditMethod
    }

    private struct Waiter {
        let kind: Kind
        let count: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private struct Held {
        let kind: Kind
        let number: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private struct State {
        var highlights: [Highlight]
        var counts: [Kind: Int] = [:]
        var listCalls: [HighlightListCall] = []
        var listLimits: [Int?] = []
        var detailIDs: [String] = []
        var editCalls: [EditCall] = []
        var deleteIDs: [String] = []
        var listResults: [Result<HighlightPage, APIError>] = []
        var detailResults: [Result<HighlightDetail, APIError>] = []
        var editResults: [Result<Void, APIError>] = []
        var deleteResults: [Result<Void, APIError>] = []
        var holds: [Kind: Set<Int>] = [:]
        var holdFrom: [Kind: Int] = [:]
        var released: [Kind: Set<Int>] = [:]
        var held: [Held] = []
        var waiters: [Waiter] = []

        func isHeld(_ kind: Kind, _ number: Int) -> Bool {
            if released[kind]?.contains(number) == true { return false }
            if holds[kind]?.contains(number) == true { return true }
            if let from = holdFrom[kind], number >= from { return true }
            return false
        }
    }

    private let state: Mutex<State>

    init(_ highlights: [Highlight]) {
        self.state = Mutex(State(highlights: highlights))
    }

    // MARK: 정하기

    /// 다음 `GET /highlights`들에 돌려줄 결과.
    func scriptList(_ results: Result<HighlightPage, APIError>...) {
        state.withLock { $0.listResults.append(contentsOf: results) }
    }

    /// 다음 `GET /highlights/{id}`들에 돌려줄 결과.
    func scriptDetail(_ results: Result<HighlightDetail, APIError>...) {
        state.withLock { $0.detailResults.append(contentsOf: results) }
    }

    /// 다음 `PATCH`들의 결과. 성공이면 서버 글을 고치고 고친 상세를 돌려준다.
    func scriptEdit(_ results: Result<Void, APIError>...) {
        state.withLock { $0.editResults.append(contentsOf: results) }
    }

    /// 다음 `DELETE`들의 결과. 성공이면 서버에서 뺀다.
    func scriptDelete(_ results: Result<Void, APIError>...) {
        state.withLock { $0.deleteResults.append(contentsOf: results) }
    }

    /// 다른 기기에서 고친 것처럼 서버 글만 바꾼다.
    func setServerText(id: String, _ text: String) {
        state.withLock { state in
            guard let index = state.highlights.firstIndex(where: { $0.id == id }) else { return }
            state.highlights[index].text = text
        }
    }

    // MARK: 멈추기

    /// 이 종류의 `number`번째 호출을 `release`까지 멈춘다.
    func hold(_ kind: Kind, call number: Int) {
        state.withLock { state in
            _ = state.holds[kind, default: []].insert(number)
        }
    }

    /// 이 종류의 다음 호출부터 모두 `releaseAll`까지 멈춘다.
    func holdFromNextCall(_ kinds: Kind...) {
        state.withLock { state in
            for kind in kinds {
                state.holdFrom[kind] = (state.counts[kind] ?? 0) + 1
            }
        }
    }

    /// 이 종류의 `number`번째 호출을 끝낸다. 아직 닿지 않았으면 닿을 때 멈추지 않는다.
    func release(_ kind: Kind, call number: Int) {
        let toResume = state.withLock { state in
            _ = state.released[kind, default: []].insert(number)
            let matching = state.held.filter { $0.kind == kind && $0.number == number }.map(\.continuation)
            state.held.removeAll { $0.kind == kind && $0.number == number }
            return matching
        }
        for continuation in toResume {
            continuation.resume()
        }
    }

    /// 멈춘 호출을 모두 끝내고, 뒤로는 멈추지 않는다.
    func releaseAll() {
        let toResume = state.withLock { state in
            state.holds = [:]
            state.holdFrom = [:]
            let all = state.held.map(\.continuation)
            state.held = []
            return all
        }
        for continuation in toResume {
            continuation.resume()
        }
    }

    /// 이 종류의 호출이 `count`번 닿으면 돌아온다. 이미 닿았으면 곧바로 돌아온다.
    /// 오지 않으면 끝나지 않으니, 부르는 테스트에 `.timeLimit`를 둔다.
    func arrival(_ kind: Kind, calls count: Int) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let arrivedAlready = state.withLock { state -> Bool in
                if (state.counts[kind] ?? 0) >= count { return true }
                state.waiters.append(Waiter(kind: kind, count: count, continuation: continuation))
                return false
            }
            if arrivedAlready { continuation.resume() }
        }
    }

    // MARK: 받은 호출

    func callCount(_ kind: Kind) -> Int {
        state.withLock { $0.counts[kind] ?? 0 }
    }

    var listCalls: [HighlightListCall] { state.withLock { $0.listCalls } }
    var listLimits: [Int?] { state.withLock { $0.listLimits } }
    var detailIDs: [String] { state.withLock { $0.detailIDs } }
    var editCalls: [EditCall] { state.withLock { $0.editCalls } }
    var deleteIDs: [String] { state.withLock { $0.deleteIDs } }

    // MARK: API

    func list(bookId: String?, query: String?, cursor: String?) async throws -> HighlightPage {
        try await list(bookId: bookId, query: query, cursor: cursor, limit: nil)
    }

    func list(bookId: String?, query: String?, cursor: String?, limit: Int?) async throws -> HighlightPage {
        try await call(.list) { state in
            state.listCalls.append(HighlightListCall(bookId: bookId, query: query, cursor: cursor))
            state.listLimits.append(limit)
            if !state.listResults.isEmpty { return state.listResults.removeFirst() }
            var items = state.highlights
            if let bookId { items = items.filter { $0.book?.id == bookId } }
            if let query { items = items.filter { $0.text.contains(query) } }
            if let limit { items = Array(items.prefix(limit)) }
            return .success(HighlightPage(items: items, nextCursor: nil))
        }
    }

    func detail(id: String) async throws -> HighlightDetail {
        try await call(.detail) { state in
            state.detailIDs.append(id)
            if !state.detailResults.isEmpty { return state.detailResults.removeFirst() }
            guard let highlight = state.highlights.first(where: { $0.id == id }) else {
                return .failure(StoreFixtures.notFound)
            }
            return .success(StoreFixtures.detail(of: highlight))
        }
    }

    func similar(id: String) async throws -> [SimilarHighlight] {
        []
    }

    func edit(id: String, text: String, method: HighlightEditMethod) async throws -> HighlightDetail {
        try await call(.edit) { state in
            state.editCalls.append(EditCall(id: id, text: text, method: method))
            if !state.editResults.isEmpty, case .failure(let error) = state.editResults.removeFirst() {
                return .failure(error)
            }
            guard let index = state.highlights.firstIndex(where: { $0.id == id }) else {
                return .failure(StoreFixtures.notFound)
            }
            state.highlights[index].text = text
            return .success(StoreFixtures.detail(of: state.highlights[index]))
        }
    }

    func aiCorrection(id: String) async throws -> AICorrection {
        throw StoreFixtures.serverError
    }

    func delete(id: String) async throws {
        try await call(.delete) { state -> Result<Void, APIError> in
            state.deleteIDs.append(id)
            let result = state.deleteResults.isEmpty ? .success(()) : state.deleteResults.removeFirst()
            if case .success = result { state.highlights.removeAll { $0.id == id } }
            return result
        }
    }

    /// 요청이 닿은 때의 상태로 결과를 정하고, 멈출 번호면 풀릴 때까지 기다린다.
    private func call<T: Sendable>(
        _ kind: Kind, _ respond: (inout State) -> Result<T, APIError>
    ) async throws -> T {
        let (number, result, arrived, shouldHold) = state.withLock { state in
            let number = (state.counts[kind] ?? 0) + 1
            state.counts[kind] = number
            let result = respond(&state)
            let arrived = state.waiters.filter { $0.kind == kind && $0.count <= number }.map(\.continuation)
            state.waiters.removeAll { $0.kind == kind && $0.count <= number }
            return (number, result, arrived, state.isHeld(kind, number))
        }
        for waiter in arrived {
            waiter.resume()
        }
        if shouldHold {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                let resumeNow = state.withLock { state -> Bool in
                    guard state.isHeld(kind, number) else { return true }
                    state.held.append(Held(kind: kind, number: number, continuation: continuation))
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        }
        return try result.get()
    }
}

enum StoreFixtures {
    static let seoul = TimeZone(identifier: "Asia/Seoul")!
    /// 2026-11-08 10:00(Asia/Seoul)
    static let now = MySentencesFixtures.date("2026-11-08T10:00:00+09:00")
    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "문장을 찾을 수 없어요")
    static let serverError = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")

    static let bookOne = HighlightBookLabel(id: "bk_1", title: "아주 작은 습관의 힘")
    static let bookTwo = HighlightBookLabel(id: "bk_2", title: "데미안")

    /// `hl_1`~`hl_3`은 `bk_1`, `hl_4`는 `bk_2`의 문장. 글은 "문장 N", 쪽은 N. 앞의 것이 더 최근.
    static let highlights: [Highlight] = (1...4).map { number in
        Highlight(
            id: "hl_\(number)",
            text: "문장 \(number)",
            page: number,
            savedAt: now.addingTimeInterval(-Double(number) * 60),
            book: number <= 3 ? bookOne : bookTwo
        )
    }

    /// 서재 가짜(`LibraryFixtures.full()`)의 최근 문장 `hl_9`, `hl_8`과 같은 글.
    static let libraryHighlights: [Highlight] = [
        Highlight(id: "hl_9", text: "작은 습관이 큰 차이를 만든다", page: 132, savedAt: now, book: bookOne),
        Highlight(
            id: "hl_8", text: "새는 알에서 나오려고 투쟁한다", page: 10, savedAt: now.addingTimeInterval(-60), book: bookTwo),
    ]

    static func detail(of highlight: Highlight) -> HighlightDetail {
        HighlightDetail(
            id: highlight.id, text: highlight.text, page: highlight.page, savedAt: highlight.savedAt,
            book: highlight.book, photoId: "ph_\(highlight.id)", actions: [])
    }

    static func detail(id: String, text: String) -> HighlightDetail {
        let highlight = highlights.first { $0.id == id } ?? highlights[0]
        return HighlightDetail(
            id: id, text: text, page: highlight.page, savedAt: highlight.savedAt, book: highlight.book,
            photoId: "ph_\(id)", actions: [])
    }

    /// 서버 가짜를 세 API에 모두 넘긴 `DataStore`.
    @MainActor
    static func store(_ server: StoreFakeHighlightServer) -> DataStore {
        DataStore(highlightsAPI: server, highlightDetailAPI: server, highlightEditAPI: server)
    }
}

/// 문장 서버 가짜를 넘긴 `AppModel` 하나. 사용자 `LibraryFixtures.userA`로, 토큰을 가진 채 시작한다.
/// 사진 큐 뿌리와 서재 캐시는 임시 폴더. 끝나면 `tearDown()`을 부른다.
@MainActor
struct DataStoreAppHarness {
    let model: AppModel
    let server: StoreFakeHighlightServer
    let tokenStore: InMemoryTokenStore
    let storage: TestDefaults
    let photoRoot: UploadQueueDirectory
    let cacheDirectory: TestDirectory

    init(server: StoreFakeHighlightServer = StoreFakeHighlightServer(StoreFixtures.highlights)) {
        let storage = TestDefaults()
        let defaults = storage.defaults
        let cacheDirectory = TestDirectory()
        let photoRoot = UploadQueueDirectory()
        let tokenStore = InMemoryTokenStore(tokens: LaunchFixtures.tokens)
        self.storage = storage
        self.photoRoot = photoRoot
        self.cacheDirectory = cacheDirectory
        self.tokenStore = tokenStore
        self.server = server
        self.model = AppModel(
            appVersion: "1.0.0",
            tokenStore: tokenStore,
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config())),
            meAPI: FakeMeAPI(.success(Me(id: LibraryFixtures.userA, agreements: LaunchFixtures.currentAgreements))),
            configStore: AppConfigStore(defaults: defaults),
            urlOpener: FakeURLOpener(),
            libraryCache: LibraryCache(directory: cacheDirectory.url),
            highlightsAPI: server,
            highlightDetailAPI: server,
            highlightEditAPI: server,
            authAPI: FakeAuthAPI(tokenStore: tokenStore),
            appleSignIn: AppleSignIn(authorizer: FakeAppleAuthorizer(.success(SignInFixtures.authorization))),
            deviceIdentity: DeviceIdentity(defaults: defaults),
            photoUploadAPI: FakePhotoUploadAPI(),
            backgroundUploader: FakeBackgroundUploader(),
            photoRootDirectory: photoRoot.url
        )
    }

    func tearDown() {
        storage.tearDown()
        photoRoot.tearDown()
        cacheDirectory.tearDown()
    }
}
