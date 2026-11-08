import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 문장 직접 고치기 테스트가 쓰는 가짜와 도우미.

/// `edit` 한 번의 입력.
struct EditCall: Sendable, Equatable {
    let id: String
    let text: String
    let method: HighlightEditMethod
}

/// `PATCH`·`ai-correction`·`DELETE` 가짜. `edit`은 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 호출을 남긴다.
///
/// `holdFirst`면 첫 `edit`은 `release()`를 부를 때까지 끝나지 않는다.
final class EditFakeHighlightAPI: HighlightEditAPI, Sendable {
    private struct State {
        var results: [Result<HighlightDetail, APIError>]
        var calls: [EditCall] = []
        var released = false
        var held: CheckedContinuation<Void, Never>?
    }

    private let state: Mutex<State>
    private let holdFirst: Bool

    init(holdFirst: Bool = false, _ results: Result<HighlightDetail, APIError>...) {
        self.holdFirst = holdFirst
        self.state = Mutex(State(results: results))
    }

    /// `edit`이 받은 호출, 받은 순서대로.
    var calls: [EditCall] {
        state.withLock { $0.calls }
    }

    var editCount: Int {
        state.withLock { $0.calls.count }
    }

    /// 멈춰 둔 첫 `edit`을 끝낸다.
    func release() {
        let held = state.withLock { state in
            state.released = true
            let held = state.held
            state.held = nil
            return held
        }
        held?.resume()
    }

    func edit(id: String, text: String, method: HighlightEditMethod) async throws -> HighlightDetail {
        let (isFirst, result) = state.withLock { state in
            state.calls.append(EditCall(id: id, text: text, method: method))
            if state.results.isEmpty {
                return (
                    state.calls.count == 1,
                    Result<HighlightDetail, APIError>.failure(
                        APIError.server(status: 500, code: "INTERNAL_ERROR", message: "넣은 결과가 없어요"))
                )
            }
            let result = state.results.count > 1 ? state.results.removeFirst() : state.results[0]
            return (state.calls.count == 1, result)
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

    func aiCorrection(id: String) async throws -> AICorrection {
        throw APIError.server(status: 500, code: "INTERNAL_ERROR", message: "이 테스트에서 쓰지 않아요")
    }

    func delete(id: String) async throws {
        throw APIError.server(status: 500, code: "INTERNAL_ERROR", message: "이 테스트에서 쓰지 않아요")
    }
}

/// 화면 모델이 보낸 `HighlightChange`를 차례로 남긴다.
@MainActor
final class EditChangeRecorder {
    var changes: [HighlightChange] = []
}

enum EditFixtures {
    static let validationFailed = APIError.server(
        status: 422, code: "VALIDATION_FAILED", message: "문장은 2000자까지 쓸 수 있어요")
    static let offline = MySentencesFixtures.offline
}

/// 상세를 불러 둔 문장 상세 화면 모델 하나와 고치기 가짜.
@MainActor
struct EditHarness {
    let model: HighlightDetailModel
    let detailAPI: FakeHighlightDetailAPI
    let editAPI: EditFakeHighlightAPI
    let recorder: EditChangeRecorder

    init(
        detail: HighlightDetail = HighlightDetailFixtures.detail(),
        editAPI: EditFakeHighlightAPI,
        editMaxLength: Int? = 2000
    ) {
        let detailAPI = FakeHighlightDetailAPI(detail: .success(detail))
        let recorder = EditChangeRecorder()
        self.detailAPI = detailAPI
        self.editAPI = editAPI
        self.recorder = recorder
        self.model = HighlightDetailModel(
            id: detail.id,
            detailAPI: detailAPI,
            editAPI: editAPI,
            editMaxLength: editMaxLength,
            onChange: { (change: HighlightChange) in recorder.changes.append(change) }
        )
    }

    /// `edit`이 `count`번 가짜에 닿을 때까지 기다린다.
    func waitForEditCalls(_ count: Int) async {
        var tries = 0
        while editAPI.editCount < count, tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }
}
