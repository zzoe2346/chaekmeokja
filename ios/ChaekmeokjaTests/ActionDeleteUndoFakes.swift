import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 해보기 지우기·실행 취소 테스트가 쓰는 시계와 도우미.

/// 손으로 미는 시계. `advance(by:)`를 부를 때만 시간이 간다.
///
/// - `sleep(until:)`은 그 시각에 닿을 때까지 멈춘다. 이미 지난 시각이면 곧바로 끝난다.
/// - 멈춘 작업을 취소하면 `CancellationError`를 던진다.
/// - `sleepCallCount`는 지금까지 받은 `sleep` 수다. 시계를 밀기 전에 화면 모델이 잠들었는지 기다리는 데 쓴다.
final class ManualClock: Clock, Sendable {
    struct Instant: InstantProtocol {
        var offset: Duration

        func advanced(by duration: Duration) -> Instant {
            Instant(offset: offset + duration)
        }

        func duration(to other: Instant) -> Duration {
            other.offset - offset
        }

        static func < (lhs: Instant, rhs: Instant) -> Bool {
            lhs.offset < rhs.offset
        }
    }

    private struct Sleeper {
        let id: Int
        let deadline: Instant
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct State {
        var now = Instant(offset: .zero)
        var sleepers: [Sleeper] = []
        var cancelledIDs: Set<Int> = []
        var nextID = 0
        var sleepCallCount = 0
    }

    private let state = Mutex(State())

    var now: Instant {
        state.withLock { $0.now }
    }

    var minimumResolution: Duration { .zero }

    /// 지금까지 받은 `sleep` 수.
    var sleepCallCount: Int {
        state.withLock { $0.sleepCallCount }
    }

    func sleep(until deadline: Instant, tolerance: Duration? = nil) async throws {
        try Task.checkCancellation()
        let id = state.withLock { state in
            state.sleepCallCount += 1
            state.nextID += 1
            return state.nextID
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let immediate: Result<Void, any Error>? = state.withLock { state in
                    if state.cancelledIDs.contains(id) { return .failure(CancellationError()) }
                    if deadline <= state.now { return .success(()) }
                    state.sleepers.append(Sleeper(id: id, deadline: deadline, continuation: continuation))
                    return nil
                }
                if let immediate { continuation.resume(with: immediate) }
            }
        } onCancel: {
            let continuation: CheckedContinuation<Void, any Error>? = state.withLock { state in
                if let index = state.sleepers.firstIndex(where: { $0.id == id }) {
                    return state.sleepers.remove(at: index).continuation
                }
                state.cancelledIDs.insert(id)
                return nil
            }
            continuation?.resume(throwing: CancellationError())
        }
    }

    /// 시간을 민다. 닿은 잠을 모두 깨운다.
    func advance(by duration: Duration) {
        let due: [CheckedContinuation<Void, any Error>] = state.withLock { state in
            state.now = state.now.advanced(by: duration)
            let now = state.now
            let due = state.sleepers.filter { $0.deadline <= now }
            state.sleepers.removeAll { $0.deadline <= now }
            return due.map(\.continuation)
        }
        for continuation in due {
            continuation.resume()
        }
    }
}

/// 가짜 API와 손으로 미는 시계를 넘긴 해보기 목록 화면 모델 하나.
/// 날짜 시계는 2026-11-08 10:00(Asia/Seoul)에 고정한다.
@MainActor
struct ActionDeleteUndoHarness {
    let model: ActionListModel
    let actionsAPI: FakeActionsAPI
    let clock: ManualClock

    init(actionsAPI: FakeActionsAPI) {
        self.actionsAPI = actionsAPI
        let clock = ManualClock()
        self.clock = clock
        let now = ActionListFixtures.now
        self.model = ActionListModel(
            store: DataStore(actionsAPI: actionsAPI),
            bookId: nil,
            now: { now },
            timeZone: ActionListFixtures.seoul,
            clock: clock
        )
    }

    /// 화면 모델이 시계에 `count`번 잠들 때까지 기다린다.
    func waitForSleeps(_ count: Int) async {
        var tries = 0
        while clock.sleepCallCount < count, tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }

    /// 시계를 민 뒤 깨어난 작업이 돌 틈을 준다. `until`이 참이 되면 곧바로 멈춘다.
    func advance(by duration: Duration, until condition: () -> Bool = { false }) async {
        clock.advance(by: duration)
        var tries = 0
        while !condition(), tries < 200 {
            tries += 1
            await Task.yield()
        }
    }
}
