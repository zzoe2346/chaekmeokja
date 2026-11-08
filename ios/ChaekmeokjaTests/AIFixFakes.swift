import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// AI로 고치기 테스트가 쓰는 가짜와 도우미.

/// `edit` 한 번의 입력.
struct AIFixEditCall: Sendable, Equatable {
    let id: String
    let text: String
    let method: HighlightEditMethod
}

/// 첫 호출을 `release()` 때까지 멈춰 두는 문. 멈추지 않게 만들면 그냥 지나간다.
final class AIFixGate: Sendable {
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

/// `ai-correction`·`PATCH` 가짜. 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 호출을 남긴다.
///
/// `holdFirstCorrection`이면 첫 `aiCorrection`이, `holdFirstEdit`이면 첫 `edit`이 `release…()`를 부를 때까지 끝나지 않는다.
final class AIFixFakeHighlightAPI: HighlightEditAPI, Sendable {
    private struct State {
        var corrections: [Result<AICorrection, APIError>]
        var edits: [Result<HighlightDetail, APIError>]
        var correctionIDs: [String] = []
        var editCalls: [AIFixEditCall] = []
        var deleteIDs: [String] = []
    }

    private static let missing = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "넣은 결과가 없어요")

    private let state: Mutex<State>
    private let correctionGate: AIFixGate
    private let editGate: AIFixGate

    init(
        corrections: [Result<AICorrection, APIError>],
        edits: [Result<HighlightDetail, APIError>] = [],
        holdFirstCorrection: Bool = false,
        holdFirstEdit: Bool = false
    ) {
        self.state = Mutex(State(corrections: corrections, edits: edits))
        self.correctionGate = AIFixGate(holds: holdFirstCorrection)
        self.editGate = AIFixGate(holds: holdFirstEdit)
    }

    /// `aiCorrection`이 받은 `id`, 받은 순서대로.
    var correctionIDs: [String] {
        state.withLock { $0.correctionIDs }
    }

    var correctionCount: Int {
        state.withLock { $0.correctionIDs.count }
    }

    /// `edit`이 받은 호출, 받은 순서대로.
    var editCalls: [AIFixEditCall] {
        state.withLock { $0.editCalls }
    }

    var editCount: Int {
        state.withLock { $0.editCalls.count }
    }

    var deleteCount: Int {
        state.withLock { $0.deleteIDs.count }
    }

    /// 멈춰 둔 첫 `aiCorrection`을 끝낸다.
    func releaseCorrection() {
        correctionGate.release()
    }

    /// 멈춰 둔 첫 `edit`을 끝낸다.
    func releaseEdit() {
        editGate.release()
    }

    func aiCorrection(id: String) async throws -> AICorrection {
        let (isFirst, result) = state.withLock { state in
            state.correctionIDs.append(id)
            let isFirst = state.correctionIDs.count == 1
            if state.corrections.isEmpty {
                return (isFirst, Result<AICorrection, APIError>.failure(Self.missing))
            }
            let result = state.corrections.count > 1 ? state.corrections.removeFirst() : state.corrections[0]
            return (isFirst, result)
        }
        if isFirst {
            await correctionGate.wait()
        }
        return try result.get()
    }

    func edit(id: String, text: String, method: HighlightEditMethod) async throws -> HighlightDetail {
        let (isFirst, result) = state.withLock { state in
            state.editCalls.append(AIFixEditCall(id: id, text: text, method: method))
            let isFirst = state.editCalls.count == 1
            if state.edits.isEmpty {
                return (isFirst, Result<HighlightDetail, APIError>.failure(Self.missing))
            }
            let result = state.edits.count > 1 ? state.edits.removeFirst() : state.edits[0]
            return (isFirst, result)
        }
        if isFirst {
            await editGate.wait()
        }
        return try result.get()
    }

    func delete(id: String) async throws {
        state.withLock { $0.deleteIDs.append(id) }
        throw APIError.server(status: 500, code: "INTERNAL_ERROR", message: "이 테스트에서 쓰지 않아요")
    }
}

/// 화면 모델이 보낸 `HighlightChange`를 차례로 남긴다.
@MainActor
final class AIFixChangeRecorder {
    var changes: [HighlightChange] = []
}

enum AIFixFixtures {
    static let rateLimited = APIError.server(status: 429, code: "RATE_LIMITED", message: "요청이 너무 많아요")
    static let unavailable = APIError.server(
        status: 503, code: "AI_CORRECTION_UNAVAILABLE", message: "AI 교정을 쓸 수 없어요")
    static let offline = APIError.network(.notConnectedToInternet)

    static func suggestion(_ text: String) -> AICorrection {
        AICorrection(changed: true, suggestedText: text)
    }

    static func unchanged(_ text: String) -> AICorrection {
        AICorrection(changed: false, suggestedText: text)
    }
}

/// 상세를 불러 둔 문장 상세 화면 모델 하나와 AI로 고치기 가짜.
@MainActor
struct AIFixHarness {
    let model: HighlightDetailModel
    let detailAPI: FakeHighlightDetailAPI
    let editAPI: AIFixFakeHighlightAPI
    let recorder: AIFixChangeRecorder

    init(
        detail: HighlightDetail = HighlightDetailFixtures.detail(),
        editAPI: AIFixFakeHighlightAPI
    ) {
        let detailAPI = FakeHighlightDetailAPI(detail: .success(detail))
        let recorder = AIFixChangeRecorder()
        self.detailAPI = detailAPI
        self.editAPI = editAPI
        self.recorder = recorder
        self.model = HighlightDetailModel(
            id: detail.id,
            detailAPI: detailAPI,
            editAPI: editAPI,
            editMaxLength: 2000,
            onChange: { (change: HighlightChange) in recorder.changes.append(change) }
        )
    }

    /// `aiCorrection`이 `count`번 가짜에 닿을 때까지 기다린다.
    func waitForCorrectionCalls(_ count: Int) async {
        var tries = 0
        while editAPI.correctionCount < count, tries < 1000 {
            tries += 1
            await Task.yield()
        }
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
