import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 쪽수 고치기·지우기 테스트가 쓰는 가짜와 도우미.

/// `changePageNumber` 한 번의 입력.
struct PageDeletePageCall: Sendable, Equatable {
    let photoId: String
    let page: Int?
}

/// 첫 호출을 `release()` 때까지 멈춰 두는 문. 멈추지 않게 만들면 그냥 지나간다.
final class PageDeleteGate: Sendable {
    private struct State {
        var released: Bool
        var held: CheckedContinuation<Void, Never>?
    }

    private let state: Mutex<State>

    init(holds: Bool) {
        self.state = Mutex(State(released: !holds))
    }

    func wait() async {
        await withCheckedContinuation { continuation in
            let resumeNow = state.withLock { state in
                if state.released { return true }
                state.held = continuation
                return false
            }
            if resumeNow { continuation.resume() }
        }
    }

    func release() {
        let held = state.withLock { state in
            state.released = true
            let held = state.held
            state.held = nil
            return held
        }
        held?.resume()
    }
}

/// `PATCH /photos/{photoId}` 가짜. 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 호출을 남긴다.
///
/// `holdFirst`이면 첫 `changePageNumber`가 `release()`를 부를 때까지 끝나지 않는다.
final class PageDeleteFakePhotosAPI: PhotosAPI, Sendable {
    private struct State {
        var results: [Result<Int?, APIError>]
        var calls: [PageDeletePageCall] = []
    }

    private static let missing = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "넣은 결과가 없어요")

    private let state: Mutex<State>
    private let gate: PageDeleteGate

    init(results: [Result<Int?, APIError>], holdFirst: Bool = false) {
        self.state = Mutex(State(results: results))
        self.gate = PageDeleteGate(holds: holdFirst)
    }

    /// `changePageNumber`가 받은 호출, 받은 순서대로.
    var calls: [PageDeletePageCall] {
        state.withLock { $0.calls }
    }

    var callCount: Int {
        state.withLock { $0.calls.count }
    }

    /// 멈춰 둔 첫 `changePageNumber`를 끝낸다.
    func release() {
        gate.release()
    }

    func imageURL(photoId: String) async throws -> PhotoImageURL {
        throw APIError.server(status: 500, code: "INTERNAL_ERROR", message: "이 테스트에서 쓰지 않아요")
    }

    func changePageNumber(photoId: String, page: Int?) async throws -> Int? {
        let (isFirst, result) = state.withLock { state in
            state.calls.append(PageDeletePageCall(photoId: photoId, page: page))
            let isFirst = state.calls.count == 1
            if state.results.isEmpty {
                return (isFirst, Result<Int?, APIError>.failure(Self.missing))
            }
            let result = state.results.count > 1 ? state.results.removeFirst() : state.results[0]
            return (isFirst, result)
        }
        if isFirst {
            await gate.wait()
        }
        return try result.get()
    }
}

/// `DELETE /highlights/{id}` 가짜. 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 `id`를 남긴다.
///
/// `holdFirst`이면 첫 `delete`가 `release()`를 부를 때까지 끝나지 않는다. `edit`·`aiCorrection`은 세기만 하고 실패한다.
final class PageDeleteFakeEditAPI: HighlightEditAPI, Sendable {
    private struct State {
        var results: [Result<Void, APIError>]
        var deleteIDs: [String] = []
        var editCount = 0
        var correctionCount = 0
    }

    private static let missing = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "넣은 결과가 없어요")
    private static let unused = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "이 테스트에서 쓰지 않아요")

    private let state: Mutex<State>
    private let gate: PageDeleteGate

    init(results: [Result<Void, APIError>] = [], holdFirst: Bool = false) {
        self.state = Mutex(State(results: results))
        self.gate = PageDeleteGate(holds: holdFirst)
    }

    /// `delete`가 받은 `id`, 받은 순서대로.
    var deleteIDs: [String] {
        state.withLock { $0.deleteIDs }
    }

    var deleteCount: Int {
        state.withLock { $0.deleteIDs.count }
    }

    var editCount: Int {
        state.withLock { $0.editCount }
    }

    /// 멈춰 둔 첫 `delete`를 끝낸다.
    func release() {
        gate.release()
    }

    func edit(id: String, text: String, method: HighlightEditMethod) async throws -> HighlightDetail {
        state.withLock { $0.editCount += 1 }
        throw Self.unused
    }

    func aiCorrection(id: String) async throws -> AICorrection {
        state.withLock { $0.correctionCount += 1 }
        throw Self.unused
    }

    func delete(id: String) async throws {
        let (isFirst, result) = state.withLock { state in
            state.deleteIDs.append(id)
            let isFirst = state.deleteIDs.count == 1
            if state.results.isEmpty {
                return (isFirst, Result<Void, APIError>.failure(Self.missing))
            }
            let result = state.results.count > 1 ? state.results.removeFirst() : state.results[0]
            return (isFirst, result)
        }
        if isFirst {
            await gate.wait()
        }
        try result.get()
    }
}

/// 화면 모델이 보낸 `HighlightChange`와 닫힘 횟수를 남긴다.
@MainActor
final class PageDeleteRecorder {
    var changes: [HighlightChange] = []
    var dismissCount = 0
}

enum PageDeleteFixtures {
    static let invalidPage = APIError.server(
        status: 422, code: "VALIDATION_FAILED", message: "쪽수는 1에서 9999 사이로 적어 주세요")
    static let conflict = APIError.server(status: 409, code: "CONFLICT", message: "사진을 아직 분석하고 있어요")
    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "문장을 찾을 수 없어요")
    static let serverError = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")
    static let offline = APIError.network(.notConnectedToInternet)
}

/// 상세를 불러 둔 문장 상세 화면 모델 하나와 쪽수·지우기 가짜. 시계는 2026-11-08 10:00(Asia/Seoul)에 고정한다.
@MainActor
struct PageDeleteHarness {
    let model: HighlightDetailModel
    let detailAPI: FakeHighlightDetailAPI
    let photosAPI: PageDeleteFakePhotosAPI
    let editAPI: PageDeleteFakeEditAPI
    let recorder: PageDeleteRecorder

    init(
        detail: HighlightDetail = HighlightDetailFixtures.detail(),
        photosAPI: PageDeleteFakePhotosAPI = PageDeleteFakePhotosAPI(results: []),
        editAPI: PageDeleteFakeEditAPI = PageDeleteFakeEditAPI()
    ) {
        let detailAPI = FakeHighlightDetailAPI(detail: .success(detail))
        let recorder = PageDeleteRecorder()
        let now = MySentencesFixtures.now
        self.detailAPI = detailAPI
        self.photosAPI = photosAPI
        self.editAPI = editAPI
        self.recorder = recorder
        self.model = HighlightDetailModel(
            id: detail.id,
            detailAPI: detailAPI,
            now: { now },
            timeZone: MySentencesFixtures.seoul,
            editAPI: editAPI,
            editMaxLength: 2000,
            onChange: { (change: HighlightChange) in recorder.changes.append(change) },
            photosAPI: photosAPI,
            onDismiss: { recorder.dismissCount += 1 }
        )
    }

    /// `changePageNumber`가 `count`번 가짜에 닿을 때까지 기다린다.
    func waitForPageCalls(_ count: Int) async {
        var tries = 0
        while photosAPI.callCount < count, tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }

    /// `delete`가 `count`번 가짜에 닿을 때까지 기다린다.
    func waitForDeleteCalls(_ count: Int) async {
        var tries = 0
        while editAPI.deleteCount < count, tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }
}
