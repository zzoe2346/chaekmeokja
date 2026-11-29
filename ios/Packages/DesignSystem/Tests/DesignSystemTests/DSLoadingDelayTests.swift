import DesignSystem
import SwiftUI
import Synchronization
import Testing

/// 돌림표는 기다림이 지나도 응답이 없을 때만 보인다(SEO-212). 기다림은 앱 설정 값이라 테스트의 1초는 시험 값이다.
/// 시간은 손으로 미는 시계(`SteppedClock`)로만 간다.
@Suite
struct DSLoadingDelayTests {
    @Test("기다림 1초(시험 값) → 999ms 밀어도 아직 끝나지 않음, 1초를 채우면 → true", .timeLimit(.minutes(1)))
    func showsAfterDelay() async {
        let clock = SteppedClock()
        let wait = Task { await DSLoadingDelay.waitToShow(after: .seconds(1), clock: clock) }
        await clock.arrival(sleeps: 1)

        clock.advance(by: .milliseconds(999))

        #expect(clock.waitingCount == 1)

        clock.advance(by: .milliseconds(1))

        #expect(await wait.value == true)
        #expect(clock.waitingCount == 0)
    }

    @Test("기다림 1초(시험 값) 동안 취소 → false. 대조군: 취소하지 않고 1초를 채우면 → true", .timeLimit(.minutes(1)))
    func cancelledReturnsFalse() async {
        let clock = SteppedClock()
        let wait = Task { await DSLoadingDelay.waitToShow(after: .seconds(1), clock: clock) }
        await clock.arrival(sleeps: 1)

        wait.cancel()

        #expect(await wait.value == false)

        // 대조군: 취소하지 않음
        let controlClock = SteppedClock()
        let control = Task { await DSLoadingDelay.waitToShow(after: .seconds(1), clock: controlClock) }
        await controlClock.arrival(sleeps: 1)

        controlClock.advance(by: .seconds(1))

        #expect(await control.value == true)
    }

    @Test("기다림 nil(받은 설정 값 없음) → 시계를 밀지 않아도 곧바로 true, 시계에 잠들지 않음", .timeLimit(.minutes(1)))
    func nilShowsAtOnce() async {
        let clock = SteppedClock()

        let shows = await DSLoadingDelay.waitToShow(after: nil, clock: clock)

        #expect(shows == true)
        #expect(clock.sleepCallCount == 0)
    }

    @Test("환경 값 dsLoadingIndicatorDelay 기본 → nil / 시험 값 1초를 넣으면 → 1초")
    @MainActor
    func environmentValue() {
        var values = EnvironmentValues()

        #expect(values.dsLoadingIndicatorDelay == nil)

        values.dsLoadingIndicatorDelay = .seconds(1)

        #expect(values.dsLoadingIndicatorDelay == .seconds(1))
    }
}

/// 손으로 미는 시계. `advance(by:)`를 부를 때만 시간이 간다.
///
/// - `sleep(until:)`은 그 시각에 닿을 때까지 멈춘다. 이미 지난 시각이면 곧바로 끝난다.
/// - 멈춘 작업을 취소하면 `CancellationError`를 던진다.
/// - `arrival(sleeps:)`는 잠이 그 수만큼 자리를 잡으면 돌아온다(시계로 기다리지 않는다).
private final class SteppedClock: Clock, Sendable {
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

    private struct Waiter {
        let count: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private struct State {
        var now = Instant(offset: .zero)
        var sleepers: [Sleeper] = []
        var cancelledIDs: Set<Int> = []
        var nextID = 0
        var sleepCallCount = 0
        var settledCount = 0
        var waiters: [Waiter] = []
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

    /// 아직 깨지 않은 잠 수.
    var waitingCount: Int {
        state.withLock { $0.sleepers.count }
    }

    /// 잠이 `count`번 자리를 잡으면(멈추거나 곧바로 끝나면) 돌아온다. 오지 않으면 끝나지 않으니 `.timeLimit`를 둔다.
    func arrival(sleeps count: Int) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let arrivedAlready = state.withLock { state -> Bool in
                if state.settledCount >= count { return true }
                state.waiters.append(Waiter(count: count, continuation: continuation))
                return false
            }
            if arrivedAlready { continuation.resume() }
        }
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
                let (immediate, arrived) = state.withLock {
                    state -> (Result<Void, any Error>?, [CheckedContinuation<Void, Never>]) in
                    let immediate: Result<Void, any Error>?
                    if state.cancelledIDs.contains(id) {
                        immediate = .failure(CancellationError())
                    } else if deadline <= state.now {
                        immediate = .success(())
                    } else {
                        state.sleepers.append(Sleeper(id: id, deadline: deadline, continuation: continuation))
                        immediate = nil
                    }
                    state.settledCount += 1
                    let settled = state.settledCount
                    let arrived = state.waiters.filter { $0.count <= settled }.map(\.continuation)
                    state.waiters.removeAll { $0.count <= settled }
                    return (immediate, arrived)
                }
                for waiter in arrived {
                    waiter.resume()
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
