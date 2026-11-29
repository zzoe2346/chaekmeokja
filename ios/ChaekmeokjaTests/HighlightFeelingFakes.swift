import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 문장 상세 "내 감상" 칸(SEO-207) 테스트가 쓰는 가짜와 도우미.

/// `saveFeeling` 한 번의 입력.
struct FeelingCall: Sendable, Equatable {
    let id: String
    let rating: Int?
    let emotions: [FeelingEmotion]
    let memo: String
}

/// 문장 상세와 감상 서버 가짜. `GET /highlights/{id}`와 `PUT /highlights/{id}/feeling`을 한 서버 상태로 답한다.
///
/// - `PUT`은 받은 세 칸으로 감상을 통째로 덮어쓰고, 세 칸이 모두 비면 지운다(`feeling: null`). 다음 `GET`이 그 값을 돌려준다.
/// - 응답은 요청이 닿은 때의 서버 상태로 만든다. 멈춘 요청은 풀린 뒤에도 그때의 값(옛 값)을 돌려준다.
/// - 모르는 `id`는 404.
/// - 종류마다 호출에 1부터 번호를 매긴다. `failFeeling`으로 정한 번호의 `PUT`은 서버 상태를 바꾸지 않고 실패한다.
/// - `hold`로 정한 번호는 `release`까지 끝나지 않는다. `arrival`은 그 종류의 호출이 그 수만큼 닿으면 돌아온다.
final class FeelingFakeHighlightServer: HighlightDetailAPI, HighlightFeelingAPI, Sendable {
    enum Kind: Sendable, Hashable {
        case detail
        case feeling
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
        var details: [String: HighlightDetail]
        var counts: [Kind: Int] = [:]
        var detailIDs: [String] = []
        var feelingCalls: [FeelingCall] = []
        var feelingFailures: [Int: APIError] = [:]
        var holds: [Kind: Set<Int>] = [:]
        var released: [Kind: Set<Int>] = [:]
        var held: [Held] = []
        var waiters: [Waiter] = []

        func isHeld(_ kind: Kind, _ number: Int) -> Bool {
            if released[kind]?.contains(number) == true { return false }
            return holds[kind]?.contains(number) == true
        }
    }

    private let state: Mutex<State>

    init(_ details: HighlightDetail...) {
        var byID: [String: HighlightDetail] = [:]
        for detail in details {
            byID[detail.id] = detail
        }
        self.state = Mutex(State(details: byID))
    }

    // MARK: 정하기

    /// `number`번째 `PUT`을 `error`로 실패시킨다. 서버 상태는 그대로.
    func failFeeling(call number: Int, _ error: APIError) {
        state.withLock { $0.feelingFailures[number] = error }
    }

    /// 지금 서버에 있는 감상.
    func serverFeeling(id: String) -> HighlightFeeling? {
        state.withLock { $0.details[id]?.feeling }
    }

    // MARK: 멈추기

    /// 이 종류의 `number`번째 호출을 `release`까지 멈춘다.
    func hold(_ kind: Kind, call number: Int) {
        state.withLock { state in
            _ = state.holds[kind, default: []].insert(number)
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

    var detailIDs: [String] { state.withLock { $0.detailIDs } }
    var feelingCalls: [FeelingCall] { state.withLock { $0.feelingCalls } }

    // MARK: API

    func detail(id: String) async throws -> HighlightDetail {
        try await call(.detail) { state in
            state.detailIDs.append(id)
            guard let detail = state.details[id] else { return .failure(FeelingFixtures.notFound) }
            return .success(detail)
        }
    }

    func similar(id: String) async throws -> [SimilarHighlight] {
        []
    }

    func saveFeeling(id: String, rating: Int?, emotions: [FeelingEmotion], memo: String) async throws
        -> HighlightDetail
    {
        try await call(.feeling) { state in
            state.feelingCalls.append(FeelingCall(id: id, rating: rating, emotions: emotions, memo: memo))
            let number = state.counts[.feeling] ?? 0
            if let error = state.feelingFailures[number] { return .failure(error) }
            guard let current = state.details[id] else { return .failure(FeelingFixtures.notFound) }
            let isEmpty = rating == nil && emotions.isEmpty && memo.isEmpty
            let feeling =
                isEmpty
                ? nil
                : HighlightFeeling(
                    rating: rating, emotions: emotions, memo: memo,
                    updatedAt: FeelingFixtures.updatedAt.addingTimeInterval(Double(number)))
            let saved = FeelingFixtures.detail(current, feeling: feeling)
            state.details[id] = saved
            return .success(saved)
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

enum FeelingFixtures {
    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "문장을 찾을 수 없어요")
    static let validationFailed = APIError.server(
        status: 422, code: "VALIDATION_FAILED", message: "입력한 내용을 확인해 주세요")
    static let offline = MySentencesFixtures.offline
    static let serverError = MySentencesFixtures.serverError

    /// 서버가 감상을 고친 때. `PUT` 번호만큼 초를 더한다.
    static let updatedAt = MySentencesFixtures.date("2026-11-20T01:00:00Z")

    static func feeling(rating: Int?, emotions: [FeelingEmotion], memo: String) -> HighlightFeeling {
        HighlightFeeling(rating: rating, emotions: emotions, memo: memo, updatedAt: updatedAt)
    }

    /// `HighlightDetailFixtures.detail`에 감상을 붙인 상세.
    static func detail(
        id: String = "hl_1", text: String = "작은 습관이 큰 차이를 만든다", feeling: HighlightFeeling? = nil
    ) -> HighlightDetail {
        detail(HighlightDetailFixtures.detail(id: id, text: text), feeling: feeling)
    }

    /// 같은 상세에 감상만 바꾼 것.
    static func detail(_ base: HighlightDetail, feeling: HighlightFeeling?) -> HighlightDetail {
        HighlightDetail(
            id: base.id,
            text: base.text,
            page: base.page,
            savedAt: base.savedAt,
            book: base.book,
            photoId: base.photoId,
            actions: base.actions,
            feeling: feeling
        )
    }

    /// 서버 가짜를 상세·감상 API에 넘긴 `DataStore`.
    @MainActor
    static func store(_ server: FeelingFakeHighlightServer) -> DataStore {
        DataStore(highlightDetailAPI: server, highlightFeelingAPI: server)
    }
}

/// 감상 서버 가짜를 넘긴 문장 상세 화면 모델 하나. `open()`이 같은 `DataStore`로 화면을 새로 연다.
@MainActor
struct HighlightFeelingHarness {
    let model: HighlightDetailModel
    let store: DataStore
    let server: FeelingFakeHighlightServer
    let id: String
    let feelingMemoMaxLength: Int?

    init(server: FeelingFakeHighlightServer, id: String = "hl_1", feelingMemoMaxLength: Int? = 500) {
        let store = FeelingFixtures.store(server)
        self.server = server
        self.store = store
        self.id = id
        self.feelingMemoMaxLength = feelingMemoMaxLength
        self.model = HighlightDetailModel(id: id, store: store, feelingMemoMaxLength: feelingMemoMaxLength)
    }

    /// 같은 `DataStore`로 문장 상세를 새로 연다(뒤로 갔다 다시 들어옴).
    func open() -> HighlightDetailModel {
        HighlightDetailModel(id: id, store: store, feelingMemoMaxLength: feelingMemoMaxLength)
    }

    /// 새 `DataStore`로 문장 상세를 연다(앱을 다시 켬). 서버 가짜는 같다.
    func openFresh() -> HighlightDetailModel {
        HighlightDetailModel(
            id: id, store: FeelingFixtures.store(server), feelingMemoMaxLength: feelingMemoMaxLength)
    }
}
