import APIClient
import Synchronization

/// `events`를 테스트 내내 받아 두는 도우미. 만든 때부터 받은 이벤트를 받은 순서대로 모은다.
///
/// 이벤트가 몇 번 왔는지 세려면 일이 끝난 뒤 `settled(within:)`로 짧게 더 기다린 다음 본다.
final class EventRecorder: Sendable {
    private let received = Mutex<[AuthEvent]>([])
    private let task: Mutex<Task<Void, Never>?> = Mutex(nil)

    init(_ events: AsyncStream<AuthEvent>) {
        let listening = Task { [weak self] in
            for await event in events {
                self?.received.withLock { $0.append(event) }
            }
        }
        task.withLock { $0 = listening }
    }

    deinit {
        task.withLock { $0?.cancel() }
    }

    /// 지금까지 받은 이벤트.
    var events: [AuthEvent] {
        received.withLock { $0 }
    }

    /// `within` 동안 더 기다린 뒤 그때까지 받은 이벤트.
    func settled(within: Duration = .milliseconds(200)) async -> [AuthEvent] {
        try? await Task.sleep(for: within)
        return events
    }
}
