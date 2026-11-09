import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 설정 바꾸기(`PATCH /me/settings`) 테스트가 쓰는 가짜와 도우미.

/// `PATCH /me/settings` 가짜.
///
/// - 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 `SettingsChange`를 받은 순서대로 남긴다.
/// - `holdResponses`면 각 요청은 `releaseNext()`를 부를 때까지 끝나지 않는다(먼저 온 요청부터 놓는다).
/// - 동시에 도는 요청 수의 최댓값을 `maxInFlight`로 센다.
final class FakeSettingsAPI: SettingsAPI, Sendable {
    private struct State {
        var results: [Result<UserSettings, APIError>]
        var calls: [SettingsChange] = []
        var inFlight = 0
        var maxInFlight = 0
        var credits = 0
        var held: [CheckedContinuation<Void, Never>] = []
    }

    static let noReply = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "넣은 결과가 없어요")

    private let state: Mutex<State>
    private let holdResponses: Bool

    init(_ results: Result<UserSettings, APIError>..., holdResponses: Bool = false) {
        self.state = Mutex(State(results: results))
        self.holdResponses = holdResponses
    }

    var calls: [SettingsChange] {
        state.withLock { $0.calls }
    }

    var callCount: Int {
        state.withLock { $0.calls.count }
    }

    var maxInFlight: Int {
        state.withLock { $0.maxInFlight }
    }

    /// 멈춰 둔 요청 중 가장 먼저 온 것 하나를 끝낸다. 아직 멈춘 요청이 없으면 다음에 오는 요청을 바로 놓는다.
    func releaseNext() {
        let continuation: CheckedContinuation<Void, Never>? = state.withLock { state in
            if state.held.isEmpty {
                state.credits += 1
                return nil
            }
            return state.held.removeFirst()
        }
        continuation?.resume()
    }

    func updateSettings(_ change: SettingsChange) async throws -> UserSettings {
        let result: Result<UserSettings, APIError> = state.withLock { state in
            state.calls.append(change)
            state.inFlight += 1
            state.maxInFlight = max(state.maxInFlight, state.inFlight)
            if state.results.isEmpty { return .failure(Self.noReply) }
            return state.results.count > 1 ? state.results.removeFirst() : state.results[0]
        }
        if holdResponses {
            await withCheckedContinuation { continuation in
                let resumeNow = state.withLock { state in
                    if state.credits > 0 {
                        state.credits -= 1
                        return true
                    }
                    state.held.append(continuation)
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        }
        state.withLock { $0.inFlight -= 1 }
        return try result.get()
    }
}

enum SettingsChangeFixtures {
    static let serverError = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")

    static func settings(reviewEnabled: Bool = true, reviewTime: String = "21:00", hidePreview: Bool) -> UserSettings {
        UserSettings(reviewEnabled: reviewEnabled, reviewTime: reviewTime, hidePreview: hidePreview)
    }
}

/// `SettingsModel` 하나와 그 가짜들(설정 바꾸기용).
@MainActor
struct SettingsChangeHarness {
    let model: SettingsModel
    let meAPI: FakeMeAPI
    let settingsAPI: FakeSettingsAPI
    let urlOpener: FakeURLOpener

    init(me: Me, settingsAPI: FakeSettingsAPI) {
        self.meAPI = FakeMeAPI(.success(me))
        self.settingsAPI = settingsAPI
        self.urlOpener = FakeURLOpener()
        self.model = SettingsModel(meAPI: meAPI, urlOpener: urlOpener, settingsAPI: settingsAPI)
    }

    /// `GET /me`가 `me`를 주는 화면을 만들고 불러온다.
    static func loaded(_ me: Me, settingsAPI: FakeSettingsAPI) async -> SettingsChangeHarness {
        let harness = SettingsChangeHarness(me: me, settingsAPI: settingsAPI)
        await harness.model.load()
        return harness
    }
}
